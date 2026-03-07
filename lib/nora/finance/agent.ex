defmodule Nora.Finance.Agent do
  @moduledoc """
  GenServer agent for the finance domain.

  Provides a public API for managing bills and subscriptions. Subscribes
  to email triage events via PubSub to detect bills from incoming emails
  using the LLM. Feeds due date reminders into the LifeAdmin queue.
  """

  use GenServer

  alias Nora.Config
  alias Nora.Finance
  alias Nora.LifeAdmin
  alias Nora.LLM

  require Logger

  @extractable_tiers [:"1", :"2"]

  # ── Public API ──────────────────────────────────────────────

  @doc "Start the Finance Agent."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Add a bill manually.

  Returns `{:ok, bill}` or `{:error, changeset}`.
  """
  @spec add_bill(integer(), map()) ::
          {:ok, Finance.Bill.t()} | {:error, Ecto.Changeset.t()}
  def add_bill(user_id, attrs) do
    GenServer.call(__MODULE__, {:add_bill, user_id, attrs})
  end

  @doc """
  List all bills (shared data).

  Returns `{:ok, bills}`.
  """
  @spec list_bills() :: {:ok, [Finance.Bill.t()]}
  def list_bills do
    GenServer.call(__MODULE__, :list_bills)
  end

  @doc """
  Get a bill by ID.

  Returns `{:ok, bill}` or `{:error, :not_found}`.
  """
  @spec get_bill(integer()) :: {:ok, Finance.Bill.t()} | {:error, :not_found}
  def get_bill(bill_id) do
    GenServer.call(__MODULE__, {:get_bill, bill_id})
  end

  @doc """
  Update a bill.

  Returns `{:ok, bill}` or `{:error, changeset | :not_found}`.
  """
  @spec update_bill(integer(), map()) ::
          {:ok, Finance.Bill.t()} | {:error, Ecto.Changeset.t() | :not_found}
  def update_bill(bill_id, attrs) do
    GenServer.call(__MODULE__, {:update_bill, bill_id, attrs})
  end

  @doc """
  Mark a bill as paid.

  Returns `{:ok, bill}` or `{:error, :not_found}`.
  """
  @spec mark_paid(integer()) :: {:ok, Finance.Bill.t()} | {:error, :not_found}
  def mark_paid(bill_id) do
    GenServer.call(__MODULE__, {:mark_paid, bill_id})
  end

  @doc """
  Add a subscription manually.

  Returns `{:ok, subscription}` or `{:error, changeset}`.
  """
  @spec add_subscription(integer(), map()) ::
          {:ok, Finance.Subscription.t()} | {:error, Ecto.Changeset.t()}
  def add_subscription(user_id, attrs) do
    GenServer.call(__MODULE__, {:add_subscription, user_id, attrs})
  end

  @doc """
  List all subscriptions.

  Returns `{:ok, subscriptions}`.
  """
  @spec list_subscriptions() :: {:ok, [Finance.Subscription.t()]}
  def list_subscriptions do
    GenServer.call(__MODULE__, :list_subscriptions)
  end

  @doc """
  Detect bills from an email using the LLM.

  Returns `{:ok, result}` with detection results or `{:error, reason}`.
  """
  @spec detect_bill_from_email(map(), map()) :: {:ok, map()} | {:error, term()}
  def detect_bill_from_email(user, message) do
    GenServer.call(__MODULE__, {:detect_bill_from_email, user, message})
  end

  @doc """
  Create LifeAdmin reminders for bills due within the given number of days.

  Returns `{:ok, count}` with the number of reminders created.
  """
  @spec create_due_date_reminders(integer()) :: {:ok, integer()}
  def create_due_date_reminders(within_days \\ 7) do
    GenServer.call(__MODULE__, {:create_due_date_reminders, within_days})
  end

  @doc """
  Mark overdue bills and escalate them.

  Returns `{:ok, count}` with the number of bills marked overdue.
  """
  @spec escalate_overdue() :: {:ok, integer()}
  def escalate_overdue do
    GenServer.call(__MODULE__, :escalate_overdue)
  end

  # ── Callbacks ───────────────────────────────────────────────

  @impl true
  def init(_opts) do
    Phoenix.PubSub.subscribe(Nora.PubSub, "email:triaged")
    {:ok, %{}}
  end

  @impl true
  def handle_call({:add_bill, user_id, attrs}, _from, state) do
    attrs = Map.put(attrs, :detected_in_user_id, user_id)
    result = Finance.create_bill(attrs)
    {:reply, result, state}
  end

  @impl true
  def handle_call(:list_bills, _from, state) do
    bills = Finance.list_bills()
    {:reply, {:ok, bills}, state}
  end

  @impl true
  def handle_call({:get_bill, bill_id}, _from, state) do
    case Finance.get_bill(bill_id) do
      nil -> {:reply, {:error, :not_found}, state}
      bill -> {:reply, {:ok, bill}, state}
    end
  end

  @impl true
  def handle_call({:update_bill, bill_id, attrs}, _from, state) do
    case Finance.get_bill(bill_id) do
      nil -> {:reply, {:error, :not_found}, state}
      bill -> {:reply, Finance.update_bill(bill, attrs), state}
    end
  end

  @impl true
  def handle_call({:mark_paid, bill_id}, _from, state) do
    case Finance.get_bill(bill_id) do
      nil -> {:reply, {:error, :not_found}, state}
      bill -> {:reply, Finance.update_bill(bill, %{status: "paid"}), state}
    end
  end

  @impl true
  def handle_call({:add_subscription, user_id, attrs}, _from, state) do
    attrs = Map.put(attrs, :detected_in_user_id, user_id)
    result = Finance.create_subscription(attrs)
    {:reply, result, state}
  end

  @impl true
  def handle_call(:list_subscriptions, _from, state) do
    subs = Finance.list_subscriptions()
    {:reply, {:ok, subs}, state}
  end

  @impl true
  def handle_call({:detect_bill_from_email, user, message}, _from, state) do
    result = do_detect_bill(user, message)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:create_due_date_reminders, within_days}, _from, state) do
    count = do_create_reminders(within_days)
    {:reply, {:ok, count}, state}
  end

  @impl true
  def handle_call(:escalate_overdue, _from, state) do
    {count, _} = Finance.mark_overdue_bills()
    do_escalate_overdue()
    {:reply, {:ok, count}, state}
  end

  @impl true
  def handle_info({:email_triaged, user, message}, state) do
    safe_handle_triaged_email(user, message)
    {:noreply, state}
  end

  # ── Private ────────────────────────────────────────────────

  defp safe_handle_triaged_email(user, message) do
    handle_triaged_email(user, message)
  rescue
    error ->
      Logger.debug("Finance Agent: error during email event handling: #{inspect(error)}")
  catch
    :exit, reason ->
      Logger.debug(
        "Finance Agent: process exited during email event handling: #{inspect(reason)}"
      )
  end

  defp handle_triaged_email(user, message) do
    if message.tier in @extractable_tiers do
      case do_detect_bill(user, message) do
        {:ok, %{is_bill: true} = result} ->
          Logger.info("Bill detected from email #{message.id}: #{result.payee}")

        {:ok, _} ->
          :ok

        {:error, _} ->
          :ok
      end
    end
  end

  defp do_detect_bill(user, message) do
    prompt = build_bill_detection_prompt(message)

    case LLM.chat(prompt, []) do
      {:ok, response} ->
        result = parse_bill_response(response)

        if result.is_bill do
          create_detected_bill(user, message, result)
        end

        {:ok, result}

      {:error, reason} ->
        Logger.warning("Failed to detect bill from email: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp build_bill_detection_prompt(message) do
    """
    You are analyzing an email to detect if it contains a bill, invoice, or payment due.

    From: #{message.from}
    Subject: #{message.subject || "(no subject)"}
    Content: #{message.snippet || "(no content)"}

    Analyze this email and respond in this exact format:
    IS_BILL: true or false
    PAYEE: <company or person name, or "none">
    AMOUNT: <dollar amount as number, or "none">
    DUE_DATE: <YYYY-MM-DD, or "none">
    IS_SUBSCRIPTION: true or false
    SERVICE_NAME: <subscription service name, or "none">
    """
  end

  defp parse_bill_response(response) do
    lines =
      response
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    %{
      is_bill: extract_bool(lines, "IS_BILL:"),
      payee: extract_field(lines, "PAYEE:"),
      amount: extract_amount(lines, "AMOUNT:"),
      due_date: extract_date(lines, "DUE_DATE:"),
      is_subscription: extract_bool(lines, "IS_SUBSCRIPTION:"),
      service_name: extract_field(lines, "SERVICE_NAME:")
    }
  end

  defp extract_field(lines, prefix) do
    case Enum.find(lines, &String.starts_with?(&1, prefix)) do
      nil -> nil
      line -> line |> String.replace_prefix(prefix, "") |> String.trim()
    end
  end

  defp extract_bool(lines, prefix) do
    case extract_field(lines, prefix) do
      "true" -> true
      _ -> false
    end
  end

  defp extract_amount(lines, prefix) do
    case extract_field(lines, prefix) do
      nil -> nil
      "none" -> nil
      amount_str -> parse_decimal(amount_str)
    end
  end

  defp parse_decimal(str) do
    str = String.replace(str, ~r/[^0-9.]/, "")

    case Decimal.parse(str) do
      {decimal, _} -> decimal
      :error -> nil
    end
  end

  defp extract_date(lines, prefix) do
    case extract_field(lines, prefix) do
      nil -> nil
      "none" -> nil
      date_str -> parse_date(date_str)
    end
  end

  defp parse_date(date_str) do
    case Date.from_iso8601(date_str) do
      {:ok, date} -> date
      _ -> nil
    end
  end

  defp create_detected_bill(user, message, result) do
    email_id = source_email_id(message)

    attrs = %{
      detected_in_user_id: user.id,
      payee: result.payee || "Unknown",
      amount: result.amount || Decimal.new("0"),
      due_date: result.due_date,
      status: "pending"
    }

    attrs = if email_id, do: Map.put(attrs, :source_email_id, email_id), else: attrs

    case Finance.create_bill(attrs) do
      {:ok, bill} ->
        maybe_create_subscription(user, result)
        Logger.info("Bill created: #{bill.payee} for $#{bill.amount}")

      {:error, reason} ->
        Logger.warning("Failed to create bill: #{inspect(reason)}")
    end
  end

  defp source_email_id(%Nora.Email.Message{id: id}), do: id
  defp source_email_id(_), do: nil

  defp maybe_create_subscription(user, %{is_subscription: true, service_name: name} = result)
       when not is_nil(name) and name != "none" do
    case Finance.find_subscription(name, user.id) do
      nil ->
        Finance.create_subscription(%{
          detected_in_user_id: user.id,
          service_name: name,
          amount: result.amount || Decimal.new("0"),
          last_charged_date: Date.utc_today()
        })

      existing ->
        check_and_record_price_change(existing, result.amount)
    end
  end

  defp maybe_create_subscription(_user, _result), do: :ok

  defp check_and_record_price_change(sub, nil), do: {:ok, sub}

  defp check_and_record_price_change(sub, new_amount) do
    case Finance.detect_price_change(sub, new_amount) do
      {:changed, old_amount, new_amount} ->
        name = Config.assistant_name()

        Logger.info(
          "#{name}: #{sub.service_name} price changed from $#{old_amount} to $#{new_amount}"
        )

        Finance.record_price_change(sub, new_amount)

      :unchanged ->
        Finance.update_subscription(sub, %{last_charged_date: Date.utc_today()})
    end
  end

  defp do_create_reminders(within_days) do
    bills = Finance.bills_due_soon(within_days)

    Enum.reduce(bills, 0, fn bill, count ->
      case ensure_life_admin_item(bill) do
        {:ok, _} -> count + 1
        _ -> count
      end
    end)
  end

  defp ensure_life_admin_item(bill) do
    deadline =
      if bill.due_date do
        DateTime.new!(bill.due_date, ~T[23:59:59], "Etc/UTC")
      end

    LifeAdmin.add_item(%{
      source_agent: "finance",
      description: "Bill due: #{bill.payee} — $#{bill.amount}",
      deadline: deadline,
      assigned_user_id: bill.detected_in_user_id
    })
  end

  defp do_escalate_overdue do
    overdue = Finance.overdue_bills()

    Enum.each(overdue, fn bill ->
      LifeAdmin.add_item(%{
        source_agent: "finance",
        description: "OVERDUE: #{bill.payee} — $#{bill.amount} was due #{bill.due_date}",
        assigned_user_id: bill.detected_in_user_id,
        escalation_rules: Jason.encode!(%{"level" => "urgent", "reason" => "overdue_bill"})
      })
    end)
  end
end
