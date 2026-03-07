defmodule Nora.Finance.AgentTest do
  use Nora.DataCase

  alias Nora.Finance
  alias Nora.Finance.Agent, as: FinanceAgent
  alias Nora.LifeAdmin

  import Mox
  import Nora.AccountsFixtures

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  # ── Bill Management ────────────────────────────────────────

  describe "add_bill/2" do
    test "adds a bill via the agent", %{user: user} do
      attrs = %{payee: "Electric Co", amount: Decimal.new("125.50")}
      assert {:ok, bill} = FinanceAgent.add_bill(user.id, attrs)
      assert bill.payee == "Electric Co"
      assert bill.detected_in_user_id == user.id
    end
  end

  describe "list_bills/0" do
    test "lists all bills", %{user: user} do
      {:ok, _} = FinanceAgent.add_bill(user.id, %{payee: "A", amount: Decimal.new("10")})
      {:ok, _} = FinanceAgent.add_bill(user.id, %{payee: "B", amount: Decimal.new("20")})
      assert {:ok, bills} = FinanceAgent.list_bills()
      assert length(bills) == 2
    end
  end

  describe "get_bill/1" do
    test "returns a bill by id", %{user: user} do
      {:ok, bill} = FinanceAgent.add_bill(user.id, %{payee: "X", amount: Decimal.new("10")})
      assert {:ok, found} = FinanceAgent.get_bill(bill.id)
      assert found.id == bill.id
    end

    test "returns error for nonexistent bill" do
      assert {:error, :not_found} = FinanceAgent.get_bill(999_999)
    end
  end

  describe "mark_paid/1" do
    test "marks a bill as paid", %{user: user} do
      {:ok, bill} = FinanceAgent.add_bill(user.id, %{payee: "X", amount: Decimal.new("10")})
      assert {:ok, updated} = FinanceAgent.mark_paid(bill.id)
      assert updated.status == "paid"
    end

    test "returns error for nonexistent bill" do
      assert {:error, :not_found} = FinanceAgent.mark_paid(999_999)
    end
  end

  # ── Subscription Management ────────────────────────────────

  describe "add_subscription/2" do
    test "adds a subscription via the agent", %{user: user} do
      attrs = %{service_name: "Netflix", amount: Decimal.new("15.99")}
      assert {:ok, sub} = FinanceAgent.add_subscription(user.id, attrs)
      assert sub.service_name == "Netflix"
      assert sub.detected_in_user_id == user.id
    end
  end

  describe "list_subscriptions/0" do
    test "lists all subscriptions", %{user: user} do
      {:ok, _} =
        FinanceAgent.add_subscription(user.id, %{
          service_name: "Netflix",
          amount: Decimal.new("15.99")
        })

      assert {:ok, subs} = FinanceAgent.list_subscriptions()
      assert length(subs) == 1
    end
  end

  # ── Bill Detection from Email ──────────────────────────────

  describe "detect_bill_from_email/2" do
    test "detects a bill from email using LLM", %{user: user} do
      message = %{
        id: 1,
        from: "billing@electric.com",
        subject: "Your January Bill",
        snippet: "Your bill of $125.50 is due on 2026-04-15",
        tier: :"1"
      }

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok,
         """
         IS_BILL: true
         PAYEE: Electric Company
         AMOUNT: 125.50
         DUE_DATE: 2026-04-15
         IS_SUBSCRIPTION: false
         SERVICE_NAME: none
         """}
      end)

      assert {:ok, result} = FinanceAgent.detect_bill_from_email(user, message)
      assert result.is_bill == true
      assert result.payee == "Electric Company"
      assert Decimal.equal?(result.amount, Decimal.new("125.50"))
      assert result.due_date == ~D[2026-04-15]
    end

    test "returns not a bill when email is not financial", %{user: user} do
      message = %{
        id: 2,
        from: "newsletter@example.com",
        subject: "Weekly Update",
        snippet: "Here's what's new this week",
        tier: :"2"
      }

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok,
         """
         IS_BILL: false
         PAYEE: none
         AMOUNT: none
         DUE_DATE: none
         IS_SUBSCRIPTION: false
         SERVICE_NAME: none
         """}
      end)

      assert {:ok, result} = FinanceAgent.detect_bill_from_email(user, message)
      assert result.is_bill == false
    end

    test "detects subscription and records price change", %{user: user} do
      # First create existing subscription at old price
      {:ok, _} =
        Finance.create_subscription(%{
          detected_in_user_id: user.id,
          service_name: "Netflix",
          amount: Decimal.new("15.00")
        })

      message = %{
        id: 3,
        from: "billing@netflix.com",
        subject: "Your Netflix bill",
        snippet: "Your monthly charge of $23.00",
        tier: :"1"
      }

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok,
         """
         IS_BILL: true
         PAYEE: Netflix
         AMOUNT: 23.00
         DUE_DATE: none
         IS_SUBSCRIPTION: true
         SERVICE_NAME: Netflix
         """}
      end)

      assert {:ok, result} = FinanceAgent.detect_bill_from_email(user, message)
      assert result.is_bill == true
      assert result.is_subscription == true

      # Verify price change was recorded
      updated_sub = Finance.find_subscription("Netflix", user.id)
      assert Decimal.equal?(updated_sub.amount, Decimal.new("23.00"))
      history = Finance.parse_price_history(updated_sub.price_history)
      assert length(history) == 1
      assert hd(history)["amount"] == "15"
    end
  end

  # ── Due Date Reminders ─────────────────────────────────────

  describe "create_due_date_reminders/1" do
    test "creates LifeAdmin items for bills due soon", %{user: user} do
      today = Date.utc_today()

      {:ok, _} =
        Finance.create_bill(%{
          detected_in_user_id: user.id,
          payee: "Electric Co",
          amount: Decimal.new("100"),
          due_date: Date.add(today, 3)
        })

      assert {:ok, count} = FinanceAgent.create_due_date_reminders(7)
      assert count == 1

      items = LifeAdmin.list_active_items()
      assert length(items) == 1
      assert hd(items).source_agent == "finance"
      assert hd(items).description =~ "Electric Co"
    end
  end

  # ── Overdue Escalation ─────────────────────────────────────

  describe "escalate_overdue/0" do
    test "marks overdue bills and creates LifeAdmin escalation items", %{user: user} do
      today = Date.utc_today()

      {:ok, bill} =
        Finance.create_bill(%{
          detected_in_user_id: user.id,
          payee: "Overdue Co",
          amount: Decimal.new("200"),
          due_date: Date.add(today, -5)
        })

      assert {:ok, 1} = FinanceAgent.escalate_overdue()

      updated = Finance.get_bill(bill.id)
      assert updated.status == "overdue"

      items = LifeAdmin.list_active_items()
      assert length(items) == 1
      assert hd(items).description =~ "OVERDUE"
      assert hd(items).description =~ "Overdue Co"
    end
  end

  # ── PubSub Email Subscription ──────────────────────────────

  describe "email:triaged PubSub" do
    test "handles triaged email events for bill detection", %{user: user} do
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok,
         """
         IS_BILL: true
         PAYEE: Water Utility
         AMOUNT: 45.00
         DUE_DATE: 2026-05-01
         IS_SUBSCRIPTION: false
         SERVICE_NAME: none
         """}
      end)

      message = %{
        id: 10,
        from: "billing@water.com",
        subject: "Your Water Bill",
        snippet: "Amount due: $45.00 by May 1",
        tier: :"1"
      }

      Phoenix.PubSub.broadcast(Nora.PubSub, "email:triaged", {:email_triaged, user, message})

      # Synchronize with all agents that subscribe to email:triaged
      _ = :sys.get_state(FinanceAgent)
      _ = :sys.get_state(Nora.Family.Agent)

      bills = Finance.list_bills()
      assert length(bills) == 1
      assert hd(bills).payee == "Water Utility"
    end

    test "ignores tier 3 and ignored emails", %{user: user} do
      # No LLM expectation — should not be called

      message = %{
        id: 11,
        from: "spam@example.com",
        subject: "Spam",
        snippet: "Buy stuff",
        tier: :"3"
      }

      Phoenix.PubSub.broadcast(Nora.PubSub, "email:triaged", {:email_triaged, user, message})
      _ = :sys.get_state(FinanceAgent)
      _ = :sys.get_state(Nora.Family.Agent)

      assert Finance.list_bills() == []
    end
  end

  # ── Bills are shared data ──────────────────────────────────

  describe "shared data visibility" do
    test "bills from one user are visible to all via list_bills", %{user: user} do
      other_user = user_fixture()

      {:ok, _} = FinanceAgent.add_bill(user.id, %{payee: "A", amount: Decimal.new("10")})

      {:ok, _} =
        FinanceAgent.add_bill(other_user.id, %{payee: "B", amount: Decimal.new("20")})

      # list_bills returns ALL bills (shared data)
      assert {:ok, bills} = FinanceAgent.list_bills()
      assert length(bills) == 2
    end
  end
end
