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
end
