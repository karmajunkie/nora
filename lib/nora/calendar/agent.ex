defmodule Nora.Calendar.Agent do
  @moduledoc """
  GenServer agent for the calendar domain.

  Provides a public API for querying cached calendar events
  and detecting scheduling conflicts. Delegates to the
  `Nora.Calendar` context module for data access.
  """

  use GenServer

  alias Nora.Calendar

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
end
