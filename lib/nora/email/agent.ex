defmodule Nora.Email.Agent do
  @moduledoc """
  GenServer agent for the email domain.

  Provides a public API for managing email fetching, VIP senders,
  and the sender classification cache. Coordinates with Gmail API
  for fetching and the Email context for persistence.
  """

  use GenServer

  alias Nora.Email
  alias Nora.Email.ActionItems
  alias Nora.Email.ReplyTracker
  alias Nora.Email.SenderCache
  alias Nora.Email.Triage
  alias Nora.Email.VIP

  require Logger

  # ── Public API ──────────────────────────────────────────────

  @doc "Start the Email Agent."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  List emails for a user, optionally filtered by tier.

  Returns `{:ok, messages}`.
  """
  @spec list_emails(integer(), keyword()) :: {:ok, [Email.Message.t()]}
  def list_emails(user_id, opts \\ []) do
    GenServer.call(__MODULE__, {:list_emails, user_id, opts})
  end

  @doc """
  Fetch new emails from Gmail for a user.

  Fetches message list, then gets details for each new message,
  stores them locally, and runs triage classification on each.
  Returns `{:ok, count}` of new emails.
  """
  @spec fetch_emails(integer()) :: {:ok, non_neg_integer()} | {:error, term()}
  def fetch_emails(user_id) do
    GenServer.call(__MODULE__, {:fetch_emails, user_id}, 30_000)
  end

  @doc """
  Run the triage pipeline on a single email message.

  Classifies the email by tier (VIP check, cache, Gmail labels, LLM)
  and triggers tier-specific actions (e.g., SMS for Tier 1).
  """
  @spec triage_email(Nora.Accounts.User.t(), Email.Message.t()) ::
          {:ok, Email.Message.t()} | {:error, term()}
  def triage_email(user, message) do
    Triage.classify(user, message)
  end

  @doc """
  Add a VIP sender for a user.

  Returns `{:ok, vip_sender}` or `{:error, changeset}`.
  """
  @spec add_vip_sender(integer(), map()) ::
          {:ok, Email.VipSender.t()} | {:error, Ecto.Changeset.t()}
  def add_vip_sender(user_id, attrs) do
    GenServer.call(__MODULE__, {:add_vip_sender, user_id, attrs})
  end

  @doc "List VIP senders for a user."
  @spec list_vip_senders(integer()) :: {:ok, [Email.VipSender.t()]}
  def list_vip_senders(user_id) do
    GenServer.call(__MODULE__, {:list_vip_senders, user_id})
  end

  @doc "Remove a VIP sender by email address."
  @spec remove_vip_sender(integer(), String.t()) :: :ok | {:error, :not_found}
  def remove_vip_sender(user_id, email_address) do
    GenServer.call(__MODULE__, {:remove_vip_sender, user_id, email_address})
  end

  @doc "Look up a cached sender classification."
  @spec cached_classification(integer(), String.t()) :: {:ok, atom()} | :miss
  def cached_classification(user_id, email_address) do
    SenderCache.get(user_id, email_address)
  end

  @doc "Cache a sender classification."
  @spec cache_classification(integer(), String.t(), atom()) :: :ok
  def cache_classification(user_id, email_address, tier) do
    SenderCache.put(user_id, email_address, tier)
  end

  # ── Callbacks ───────────────────────────────────────────────

  @impl true
  def init(_opts) do
    {:ok, %{}}
  end

  @impl true
  def handle_call({:list_emails, user_id, opts}, _from, state) do
    messages = Email.list_messages(user_id, opts)
    {:reply, {:ok, messages}, state}
  end

  @impl true
  def handle_call({:fetch_emails, user_id}, _from, state) do
    result = do_fetch_emails(user_id)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:add_vip_sender, user_id, attrs}, _from, state) do
    result = VIP.add_sender(user_id, attrs)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:list_vip_senders, user_id}, _from, state) do
    senders = VIP.list_senders(user_id)
    {:reply, {:ok, senders}, state}
  end

  @impl true
  def handle_call({:remove_vip_sender, user_id, email_address}, _from, state) do
    case VIP.remove_sender(user_id, email_address) do
      {:ok, _sender} -> {:reply, :ok, state}
      {:error, reason} -> {:reply, {:error, reason}, state}
    end
  end

  # ── Private ────────────────────────────────────────────────

  defp do_fetch_emails(user_id) do
    with {:ok, oauth_token} <- get_google_token(user_id),
         {:ok, message_list} <- fetch_message_list(oauth_token.access_token, user_id) do
      user = Nora.Accounts.get_user!(user_id)
      count = process_messages(user, oauth_token.access_token, message_list)
      {:ok, count}
    end
  end

  defp fetch_message_list(access_token, user_id) do
    query =
      case Email.get_last_poll_at(user_id) do
        nil ->
          # First poll — get recent emails
          "newer_than:30d"

        _last_poll ->
          "newer_than:1d"
      end

    gmail_api().list_messages(access_token, q: query)
  end

  defp process_messages(user, access_token, message_list) do
    message_list
    |> Enum.reduce(0, fn %{"id" => gmail_id}, count ->
      if Email.get_message_by_gmail_id(user.id, gmail_id) do
        count
      else
        count + fetch_and_store(user, access_token, gmail_id)
      end
    end)
  end

  defp fetch_and_store(user, access_token, gmail_id) do
    with {:ok, detail} <- gmail_api().get_message(access_token, gmail_id),
         {:ok, msg} <- Email.upsert_from_gmail(user.id, detail),
         {:ok, triaged} <- Triage.classify(user, msg) do
      run_post_triage(user, triaged)
      1
    else
      {:error, reason} ->
        Logger.warning(
          "Failed to fetch/store/triage Gmail message #{gmail_id}: #{inspect(reason)}"
        )

        0
    end
  end

  defp run_post_triage(user, message) do
    # Extract action items from Tier 1/2 emails (Tier 3/ignored are skipped inside)
    case ActionItems.extract(user, message) do
      {:ok, items} when items != [] -> ActionItems.propose_tasks(user, items)
      _ -> :ok
    end

    # Track reply status
    ReplyTracker.track(message)
  end

  defp get_google_token(user_id) do
    Nora.Accounts.get_oauth_token(user_id, :google)
  end

  defp gmail_api do
    Application.get_env(:nora, :gmail_api, Nora.Email.GmailAPIClient)
  end
end
