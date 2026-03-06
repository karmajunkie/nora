defmodule Nora.Calendar.Agent do
  @moduledoc """
  GenServer agent for the calendar domain.

  Provides a public API for querying cached calendar events,
  detecting scheduling conflicts, and proposing event mutations
  (create/update/delete) through the ApprovalManager. Approved
  mutations are executed against both the Google Calendar API
  and the local cache.
  """

  use GenServer

  alias Nora.Accounts
  alias Nora.Approval.Manager, as: ApprovalManager
  alias Nora.Calendar

  require Logger

  # ── Public API ──────────────────────────────────────────────

  @doc "Start the Calendar Agent."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Query events for a user within a date range.

  Returns `{:ok, events}` with events in the given range.
  """
  @spec query_events(integer(), {DateTime.t(), DateTime.t()}) :: {:ok, [Calendar.Event.t()]}
  def query_events(user_id, {start_dt, end_dt}) do
    GenServer.call(__MODULE__, {:query_events, user_id, start_dt, end_dt})
  end

  @doc """
  Detect conflicting events for a user or list of users.

  Returns `{:ok, conflicts}` with any overlapping events.
  """
  @spec detect_conflicts(integer() | [integer()], DateTime.t(), DateTime.t()) ::
          {:ok, [Calendar.Event.t()]}
  def detect_conflicts(user_ids, proposed_start, proposed_end) do
    GenServer.call(__MODULE__, {:detect_conflicts, user_ids, proposed_start, proposed_end})
  end

  @doc """
  Propose creating a new event. Goes through the approval flow.

  On approval, creates the event in Google Calendar and the local cache.
  Returns `{:ok, approval}` or `{:error, reason}`.
  """
  @spec propose_create_event(integer(), map()) ::
          {:ok, Nora.Approval.Approval.t()} | {:error, term()}
  def propose_create_event(user_id, event_attrs) do
    GenServer.call(__MODULE__, {:propose_create, user_id, event_attrs})
  end

  @doc """
  Propose updating an existing event. Goes through the approval flow.

  On approval, updates the event in Google Calendar and the local cache.
  Returns `{:ok, approval}` or `{:error, reason}`.
  """
  @spec propose_update_event(integer(), integer(), map()) ::
          {:ok, Nora.Approval.Approval.t()} | {:error, term()}
  def propose_update_event(user_id, event_id, update_attrs) do
    GenServer.call(__MODULE__, {:propose_update, user_id, event_id, update_attrs})
  end

  @doc """
  Propose deleting an event. Goes through the approval flow.

  On approval, deletes the event from Google Calendar and the local cache.
  Returns `{:ok, approval}` or `{:error, reason}`.
  """
  @spec propose_delete_event(integer(), integer()) ::
          {:ok, Nora.Approval.Approval.t()} | {:error, term()}
  def propose_delete_event(user_id, event_id) do
    GenServer.call(__MODULE__, {:propose_delete, user_id, event_id})
  end

  # ── Callbacks ───────────────────────────────────────────────

  @impl true
  def init(_opts) do
    {:ok, %{}}
  end

  @impl true
  def handle_call({:query_events, user_id, start_dt, end_dt}, _from, state) do
    events = Calendar.list_events(user_id, start_dt, end_dt)
    {:reply, {:ok, events}, state}
  end

  @impl true
  def handle_call({:detect_conflicts, user_ids, proposed_start, proposed_end}, _from, state) do
    conflicts = Calendar.detect_conflicts(user_ids, proposed_start, proposed_end)
    {:reply, {:ok, conflicts}, state}
  end

  @impl true
  def handle_call({:propose_create, user_id, event_attrs}, _from, state) do
    result = do_propose_create(user_id, event_attrs)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:propose_update, user_id, event_id, update_attrs}, _from, state) do
    result = do_propose_update(user_id, event_id, update_attrs)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:propose_delete, user_id, event_id}, _from, state) do
    result = do_propose_delete(user_id, event_id)
    {:reply, result, state}
  end

  # ── Private ────────────────────────────────────────────────

  defp do_propose_create(user_id, event_attrs) do
    with {:ok, oauth_token} <- get_google_token(user_id) do
      payload = %{
        "title" => event_attrs["title"],
        "start_time" => event_attrs["start_time"],
        "end_time" => event_attrs["end_time"],
        "location" => event_attrs["location"]
      }

      callback = fn approved_payload ->
        execute_create(user_id, oauth_token.access_token, approved_payload)
      end

      ApprovalManager.request_approval("calendar", user_id, "create_event", payload, callback)
    end
  end

  defp do_propose_update(user_id, event_id, update_attrs) do
    with {:ok, oauth_token} <- get_google_token(user_id),
         {:ok, event} <- fetch_event(event_id) do
      payload =
        Map.merge(%{"event_id" => event_id, "google_id" => event.google_id}, update_attrs)

      callback = fn approved_payload ->
        execute_update(user_id, oauth_token.access_token, approved_payload)
      end

      ApprovalManager.request_approval("calendar", user_id, "update_event", payload, callback)
    end
  end

  defp do_propose_delete(user_id, event_id) do
    with {:ok, oauth_token} <- get_google_token(user_id),
         {:ok, event} <- fetch_event(event_id) do
      payload = %{
        "event_id" => event_id,
        "google_id" => event.google_id,
        "title" => event.title
      }

      callback = fn approved_payload ->
        execute_delete(oauth_token.access_token, approved_payload)
      end

      ApprovalManager.request_approval("calendar", user_id, "delete_event", payload, callback)
    end
  end

  defp execute_create(user_id, access_token, payload) do
    google_params = %{
      "summary" => payload["title"],
      "start" => %{"dateTime" => payload["start_time"]},
      "end" => %{"dateTime" => payload["end_time"]},
      "location" => payload["location"]
    }

    case google_api().create_event(access_token, google_params) do
      {:ok, google_event} ->
        Calendar.create_event(%{
          user_id: user_id,
          google_id: google_event["id"],
          title: payload["title"],
          start_time: parse_datetime(payload["start_time"]),
          end_time: parse_datetime(payload["end_time"]),
          location: payload["location"],
          synced_at: DateTime.utc_now() |> DateTime.truncate(:second)
        })

      {:error, reason} ->
        Logger.error("Failed to create Google Calendar event: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp execute_update(user_id, access_token, payload) do
    event_id = payload["event_id"]
    google_id = payload["google_id"]
    clean_payload = Map.drop(payload, ["event_id", "google_id", "modification_request"])
    update_params = build_google_update_params(clean_payload)

    with {:ok, _google_event} <- google_api().update_event(access_token, google_id, update_params),
         {:ok, event} <- fetch_event(event_id) do
      local_attrs = Map.new(clean_payload, fn {k, v} -> {String.to_existing_atom(k), v} end)
      Calendar.update_event(event, local_attrs)
    else
      {:error, :event_not_found} ->
        Logger.warning("Local event #{event_id} not found for update after Google sync")
        {:error, :event_not_found}

      {:error, reason} ->
        Logger.error(
          "Failed to update Google Calendar event #{google_id} for user #{user_id}: #{inspect(reason)}"
        )

        {:error, reason}
    end
  end

  defp execute_delete(access_token, payload) do
    google_id = payload["google_id"]
    event_id = payload["event_id"]

    case google_api().delete_event(access_token, google_id) do
      :ok ->
        event = Calendar.get_event(event_id)
        if event, do: Calendar.delete_event(event)
        :ok

      {:error, reason} ->
        Logger.error("Failed to delete Google Calendar event #{google_id}: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp get_google_token(user_id) do
    case Accounts.get_oauth_token(user_id, :google) do
      {:ok, token} -> {:ok, token}
      {:error, _} -> {:error, :no_google_token}
    end
  end

  defp fetch_event(event_id) do
    case Calendar.get_event(event_id) do
      nil -> {:error, :event_not_found}
      event -> {:ok, event}
    end
  end

  defp google_api do
    Application.get_env(:nora, :google_calendar_api, Nora.Calendar.GoogleCalendarAPIClient)
  end

  defp parse_datetime(dt_string) when is_binary(dt_string) do
    {:ok, dt, _offset} = DateTime.from_iso8601(dt_string)
    DateTime.truncate(dt, :second)
  end

  defp build_google_update_params(attrs) do
    params = %{}

    params =
      if Map.has_key?(attrs, "title"),
        do: Map.put(params, "summary", attrs["title"]),
        else: params

    params =
      if Map.has_key?(attrs, "start_time"),
        do: Map.put(params, "start", %{"dateTime" => attrs["start_time"]}),
        else: params

    params =
      if Map.has_key?(attrs, "end_time"),
        do: Map.put(params, "end", %{"dateTime" => attrs["end_time"]}),
        else: params

    params =
      if Map.has_key?(attrs, "location"),
        do: Map.put(params, "location", attrs["location"]),
        else: params

    params
  end
end
