defmodule Nora.Approval.Manager do
  @moduledoc """
  Manages the approval lifecycle for agent-proposed actions.

  All domain agent mutations go through this module before execution.
  Creates approval records, sends SMS proposals with numbered options,
  handles user responses (approve/reject), and executes callbacks on approval.

  Callbacks are stored in an ETS table keyed by approval ID so they survive
  across message boundaries but not process restarts (which is acceptable
  since pending approvals can be re-proposed by agents).
  """

  use GenServer

  import Ecto.Query

  alias Nora.Accounts
  alias Nora.Approval.Approval
  alias Nora.Channels.SMS
  alias Nora.Config
  alias Nora.Repo

  require Logger

  # ── Public API ──────────────────────────────────────────────

  @doc "Start the Approval Manager."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Request approval for an agent-proposed action.

  Creates an approval record, formats an SMS with numbered options,
  and sends it to the user. The `callback_fn` is stored and invoked
  if the user approves.

  Returns `{:ok, %Approval{}}` on success or `{:error, reason}` on failure.
  """
  @spec request_approval(String.t(), integer(), String.t(), map(), function()) ::
          {:ok, Approval.t()} | {:error, term()}
  def request_approval(agent, user_id, action_type, payload, callback_fn) do
    GenServer.call(
      __MODULE__,
      {:request_approval, agent, user_id, action_type, payload, callback_fn}
    )
  end

  @doc """
  Handle a user's response to a pending approval.

  Accepts the approval ID and the user's reply string:
  - "1" = Approve (executes callback)
  - "3" = Cancel/Reject

  Returns `{:ok, %Approval{}}` or `{:error, reason}`.
  """
  @spec handle_response(integer(), String.t()) ::
          {:ok, Approval.t()} | {:error, term()}
  def handle_response(approval_id, response) do
    GenServer.call(__MODULE__, {:handle_response, approval_id, response})
  end

  @doc """
  List pending approvals for a user.

  Returns a list of `%Approval{}` records with status `:pending`.
  """
  @spec pending_for_user(integer()) :: [Approval.t()]
  def pending_for_user(user_id) do
    GenServer.call(__MODULE__, {:pending_for_user, user_id})
  end

  # ── Callbacks ───────────────────────────────────────────────

  @impl true
  def init(_opts) do
    table = :ets.new(:approval_callbacks, [:set, :private])
    {:ok, %{callbacks: table}}
  end

  @impl true
  def handle_call(
        {:request_approval, agent, user_id, action_type, payload, callback_fn},
        _from,
        state
      ) do
    case do_request_approval(agent, user_id, action_type, payload, callback_fn, state) do
      {:ok, approval} ->
        {:reply, {:ok, approval}, state}

      {:error, reason} ->
        {:reply, {:error, reason}, state}
    end
  end

  @impl true
  def handle_call({:handle_response, approval_id, response}, _from, state) do
    result = do_handle_response(approval_id, response, state)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:pending_for_user, user_id}, _from, state) do
    approvals = do_pending_for_user(user_id)
    {:reply, approvals, state}
  end

  # ── Private ─────────────────────────────────────────────────

  defp do_request_approval(agent, user_id, action_type, payload, callback_fn, state) do
    user = Accounts.get_user!(user_id)
    expires_at = DateTime.add(DateTime.utc_now(), Config.approval_timeout(), :second)

    attrs = %{
      user_id: user_id,
      agent: agent,
      action_type: action_type,
      payload: payload,
      status: :pending,
      expires_at: DateTime.truncate(expires_at, :second)
    }

    with {:ok, approval} <- create_approval(attrs),
         :ok <- send_approval_sms(user, approval) do
      :ets.insert(state.callbacks, {approval.id, callback_fn})
      {:ok, approval}
    end
  end

  defp create_approval(attrs) do
    %Approval{}
    |> Approval.changeset(attrs)
    |> Repo.insert()
  end

  defp send_approval_sms(user, approval) do
    body = format_approval_sms(approval)

    case SMS.send_message(user.phone_number, body) do
      {:ok, _} ->
        :ok

      {:error, reason} ->
        Logger.error("Failed to send approval SMS to #{user.phone_number}: #{inspect(reason)}")
        Repo.delete!(approval)
        {:error, reason}
    end
  end

  defp format_approval_sms(approval) do
    name = Config.assistant_name()

    """
    #{name}: #{approval.agent} wants to #{approval.action_type}
    #{format_payload(approval.payload)}

    Reply:
    1 = Approve
    2 = Modify
    3 = Cancel
    4 = Pass to partner\
    """
  end

  defp format_payload(payload) when is_map(payload) do
    Enum.map_join(payload, "\n", fn {k, v} -> "  #{k}: #{v}" end)
  end

  defp do_handle_response(approval_id, response, state) do
    case Repo.get(Approval, approval_id) do
      nil ->
        {:error, :not_found}

      %Approval{status: status} when status != :pending ->
        {:error, :not_pending}

      approval ->
        process_response(approval, response, state)
    end
  end

  defp process_response(approval, "1", state) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    {:ok, updated} =
      approval
      |> Approval.changeset(%{status: :approved, responded_at: now})
      |> Repo.update()

    execute_callback(updated.id, updated.payload, state)
    send_confirmation_sms(updated, :approved)

    {:ok, updated}
  end

  defp process_response(approval, "3", _state) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    {:ok, updated} =
      approval
      |> Approval.changeset(%{status: :rejected, responded_at: now})
      |> Repo.update()

    send_confirmation_sms(updated, :rejected)

    {:ok, updated}
  end

  defp process_response(_approval, _response, _state) do
    {:error, :invalid_response}
  end

  defp execute_callback(approval_id, payload, state) do
    case :ets.lookup(state.callbacks, approval_id) do
      [{^approval_id, callback_fn}] ->
        callback_fn.(payload)
        :ets.delete(state.callbacks, approval_id)

      [] ->
        Logger.warning("No callback found for approval #{approval_id}")
        :ok
    end
  end

  defp send_confirmation_sms(approval, :approved) do
    user = Accounts.get_user!(approval.user_id)
    name = Config.assistant_name()
    body = "#{name}: Approved! #{approval.agent} will #{approval.action_type} now."

    case SMS.send_message(user.phone_number, body) do
      {:ok, _} -> :ok
      {:error, reason} -> Logger.error("Failed to send confirmation SMS: #{inspect(reason)}")
    end
  end

  defp send_confirmation_sms(approval, :rejected) do
    user = Accounts.get_user!(approval.user_id)
    name = Config.assistant_name()
    body = "#{name}: Cancelled. #{approval.agent} #{approval.action_type} will not proceed."

    case SMS.send_message(user.phone_number, body) do
      {:ok, _} -> :ok
      {:error, reason} -> Logger.error("Failed to send rejection SMS: #{inspect(reason)}")
    end
  end

  defp do_pending_for_user(user_id) do
    Approval
    |> where([a], a.user_id == ^user_id and a.status == :pending)
    |> order_by([a], asc: a.inserted_at)
    |> Repo.all()
  end
end
