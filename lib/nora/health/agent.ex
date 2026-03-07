defmodule Nora.Health.Agent do
  @moduledoc """
  GenServer agent for the health and wellness domain.

  Provides a public API for managing health records including appointments,
  medications, and preventive care. Integrates with the ApprovalManager
  to propose calendar events for appointments (showing as "appointment"
  on the shared calendar for privacy).
  """

  use GenServer

  alias Nora.Approval.Manager, as: ApprovalManager
  alias Nora.Health

  require Logger

  # ── Public API ──────────────────────────────────────────────

  @doc "Start the Health Agent."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Add a health record for a user.

  Returns `{:ok, record}` or `{:error, changeset}`.
  """
  @spec add_record(integer(), map()) ::
          {:ok, Health.Record.t()} | {:error, Ecto.Changeset.t()}
  def add_record(user_id, attrs) do
    GenServer.call(__MODULE__, {:add_record, user_id, attrs})
  end

  @doc """
  List all health records for a user.

  Returns `{:ok, records}`.
  """
  @spec list_records(integer()) :: {:ok, [Health.Record.t()]}
  def list_records(user_id) do
    GenServer.call(__MODULE__, {:list_records, user_id})
  end

  @doc """
  Get a health record by ID.

  Returns `{:ok, record}` or `{:error, :not_found}`.
  """
  @spec get_record(integer()) :: {:ok, Health.Record.t()} | {:error, :not_found}
  def get_record(record_id) do
    GenServer.call(__MODULE__, {:get_record, record_id})
  end

  @doc """
  Update a health record.

  Returns `{:ok, record}` or `{:error, changeset | :not_found}`.
  """
  @spec update_record(integer(), map()) ::
          {:ok, Health.Record.t()} | {:error, Ecto.Changeset.t() | :not_found}
  def update_record(record_id, attrs) do
    GenServer.call(__MODULE__, {:update_record, record_id, attrs})
  end

  @doc """
  Delete a health record.

  Returns `{:ok, record}` or `{:error, :not_found}`.
  """
  @spec delete_record(integer()) :: {:ok, Health.Record.t()} | {:error, :not_found}
  def delete_record(record_id) do
    GenServer.call(__MODULE__, {:delete_record, record_id})
  end

  @doc """
  Propose a calendar event for a health appointment.

  Creates an approval request to add the appointment to the shared
  calendar. The event title is redacted to "appointment" for privacy.
  Returns `{:ok, approval}` or `{:error, reason}`.
  """
  @spec propose_calendar_event(integer(), integer()) ::
          {:ok, Nora.Approval.Approval.t()} | {:error, term()}
  def propose_calendar_event(user_id, record_id) do
    GenServer.call(__MODULE__, {:propose_calendar_event, user_id, record_id})
  end

  # ── Callbacks ───────────────────────────────────────────────

  @impl true
  def init(_opts) do
    {:ok, %{}}
  end

  @impl true
  def handle_call({:add_record, user_id, attrs}, _from, state) do
    attrs = Map.put(attrs, :user_id, user_id)
    result = Health.create_record(attrs)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:list_records, user_id}, _from, state) do
    records = Health.list_records(user_id)
    {:reply, {:ok, records}, state}
  end

  @impl true
  def handle_call({:get_record, record_id}, _from, state) do
    case Health.get_record(record_id) do
      nil -> {:reply, {:error, :not_found}, state}
      record -> {:reply, {:ok, record}, state}
    end
  end

  @impl true
  def handle_call({:update_record, record_id, attrs}, _from, state) do
    case Health.get_record(record_id) do
      nil -> {:reply, {:error, :not_found}, state}
      record -> {:reply, Health.update_record(record, attrs), state}
    end
  end

  @impl true
  def handle_call({:delete_record, record_id}, _from, state) do
    case Health.get_record(record_id) do
      nil -> {:reply, {:error, :not_found}, state}
      record -> {:reply, Health.delete_record(record), state}
    end
  end

  @impl true
  def handle_call({:propose_calendar_event, user_id, record_id}, _from, state) do
    result = do_propose_calendar_event(user_id, record_id)
    {:reply, result, state}
  end

  # ── Private ────────────────────────────────────────────────

  defp do_propose_calendar_event(user_id, record_id) do
    case Health.get_record(record_id) do
      nil ->
        {:error, :not_found}

      record ->
        next_date = record.next_date || Date.utc_today()
        start_time = DateTime.new!(next_date, ~T[09:00:00], "Etc/UTC")
        end_time = DateTime.new!(next_date, ~T[10:00:00], "Etc/UTC")

        payload = %{
          "title" => "appointment",
          "start_time" => DateTime.to_iso8601(start_time),
          "end_time" => DateTime.to_iso8601(end_time),
          "record_id" => record_id
        }

        callback = fn approved_payload ->
          Nora.Calendar.create_event(%{
            user_id: user_id,
            title: approved_payload["title"],
            start_time: start_time,
            end_time: end_time,
            privacy_tier: :strategic
          })
        end

        ApprovalManager.request_approval("health", user_id, "create_event", payload, callback)
    end
  end
end
