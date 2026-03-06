defmodule Nora.Calendar do
  @moduledoc """
  Context module for calendar event persistence and queries.

  Provides CRUD operations for calendar events, conflict detection
  across users, and privacy-aware event listing for household members.
  """

  import Ecto.Query

  alias Nora.Calendar.Event
  alias Nora.Repo

  # ── Public API ──────────────────────────────────────────────

  @doc """
  Create a new calendar event.
  """
  @spec create_event(map()) :: {:ok, Event.t()} | {:error, Ecto.Changeset.t()}
  def create_event(attrs) do
    %Event{}
    |> Event.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Get a single event by ID. Returns nil if not found.
  """
  @spec get_event(integer()) :: Event.t() | nil
  def get_event(id) do
    Repo.get(Event, id)
  end

  @doc """
  Update an existing event.
  """
  @spec update_event(Event.t(), map()) :: {:ok, Event.t()} | {:error, Ecto.Changeset.t()}
  def update_event(%Event{} = event, attrs) do
    event
    |> Event.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Delete a calendar event.
  """
  @spec delete_event(Event.t()) :: {:ok, Event.t()} | {:error, Ecto.Changeset.t()}
  def delete_event(%Event{} = event) do
    Repo.delete(event)
  end

  @doc """
  Upsert an event from Google Calendar sync data.

  If an event with the same `google_id` and `user_id` exists, it is updated.
  Otherwise a new event is created. Returns `{:ok, event}`.
  """
  @spec upsert_from_google(integer(), map()) :: {:ok, Event.t()} | {:error, Ecto.Changeset.t()}
  def upsert_from_google(user_id, google_event) do
    google_id = google_event["id"]

    attrs = %{
      user_id: user_id,
      google_id: google_id,
      title: google_event["summary"] || "(No title)",
      start_time: parse_google_datetime(google_event["start"]),
      end_time: parse_google_datetime(google_event["end"]),
      location: google_event["location"],
      attendees: parse_attendees(google_event["attendees"]),
      recurrence: parse_recurrence(google_event["recurrence"]),
      synced_at: DateTime.utc_now() |> DateTime.truncate(:second)
    }

    case get_event_by_google_id(user_id, google_id) do
      nil -> create_event(attrs)
      existing -> update_event(existing, attrs)
    end
  end

  @doc """
  Get an event by its Google Calendar ID for a specific user.
  """
  @spec get_event_by_google_id(integer(), String.t()) :: Event.t() | nil
  def get_event_by_google_id(user_id, google_id) do
    Event
    |> where([e], e.user_id == ^user_id and e.google_id == ^google_id)
    |> Repo.one()
  end

  @doc """
  Delete local events that are no longer present in Google Calendar.

  Given a user_id and a list of google_ids from the latest sync,
  removes any local events with google_ids not in that list
  within the sync time window.
  """
  @spec remove_stale_events(integer(), [String.t()], DateTime.t(), DateTime.t()) ::
          {integer(), nil}
  def remove_stale_events(user_id, google_ids, start_dt, end_dt) do
    Event
    |> where([e], e.user_id == ^user_id)
    |> where([e], not is_nil(e.google_id))
    |> where([e], e.start_time >= ^start_dt and e.start_time < ^end_dt)
    |> where([e], e.google_id not in ^google_ids)
    |> Repo.delete_all()
  end

  @doc """
  List events for a user within a date range.

  Returns events where start_time falls within [start_dt, end_dt).
  """
  @spec list_events(integer(), DateTime.t(), DateTime.t()) :: [Event.t()]
  def list_events(user_id, start_dt, end_dt) do
    Event
    |> where([e], e.user_id == ^user_id)
    |> where([e], e.start_time >= ^start_dt and e.start_time < ^end_dt)
    |> order_by([e], asc: e.start_time)
    |> Repo.all()
  end

  @doc """
  Detect conflicting events for a user or list of users.

  Returns events that overlap with the given time window.
  Two events conflict when one starts before the other ends and
  ends after the other starts (excluding exact boundary matches).

  Accepts a single user_id or a list of user_ids for cross-user
  conflict detection.
  """
  @spec detect_conflicts(integer() | [integer()], DateTime.t(), DateTime.t()) :: [Event.t()]
  def detect_conflicts(user_ids, proposed_start, proposed_end) do
    user_ids = List.wrap(user_ids)

    Event
    |> where([e], e.user_id in ^user_ids)
    |> where([e], e.start_time < ^proposed_end and e.end_time > ^proposed_start)
    |> order_by([e], asc: e.start_time)
    |> Repo.all()
  end

  @doc """
  List events for a user with privacy filtering applied for the requesting user.

  When the requesting user is the owner, all events are returned as-is.
  When the requesting user is a different household member:
  - `:shared` events are returned fully
  - `:strategic` events are redacted (title becomes "busy", sensitive fields removed)
  - `:private` events are excluded entirely
  """
  @spec list_events_with_privacy(integer(), integer(), DateTime.t(), DateTime.t()) :: [map()]
  def list_events_with_privacy(owner_id, requesting_user_id, start_dt, end_dt) do
    owner_id
    |> list_events(start_dt, end_dt)
    |> Enum.map(fn event -> apply_privacy(event, owner_id, requesting_user_id) end)
    |> Enum.reject(&is_nil/1)
  end

  # ── Private ─────────────────────────────────────────────────

  defp apply_privacy(event, owner_id, requesting_user_id) do
    if requesting_user_id == owner_id do
      event
    else
      case event.privacy_tier do
        :shared -> event
        :strategic -> redact_event(event)
        :private -> nil
      end
    end
  end

  defp redact_event(event) do
    %{event | title: "busy", location: nil, attendees: [], recurrence: nil}
  end

  defp parse_google_datetime(nil), do: nil

  defp parse_google_datetime(%{"dateTime" => dt}) do
    {:ok, parsed, _offset} = DateTime.from_iso8601(dt)
    DateTime.truncate(parsed, :second)
  end

  defp parse_google_datetime(%{"date" => date_str}) do
    {:ok, date} = Date.from_iso8601(date_str)
    DateTime.new!(date, ~T[00:00:00], "Etc/UTC")
  end

  defp parse_attendees(nil), do: []

  defp parse_attendees(attendees) when is_list(attendees) do
    Enum.map(attendees, fn a -> a["email"] || "" end)
  end

  defp parse_recurrence(nil), do: nil
  defp parse_recurrence([rule | _]), do: rule
  defp parse_recurrence(rule) when is_binary(rule), do: rule
end
