defmodule Nora.FinanceTest do
  use Nora.DataCase

  alias Nora.Finance
  alias Nora.Finance.Bill
  alias Nora.Finance.Subscription

  import Nora.AccountsFixtures

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  # ── Bills CRUD ─────────────────────────────────────────────

  describe "create_bill/1" do
    test "creates a bill with valid attrs", %{user: user} do
      attrs = %{
        detected_in_user_id: user.id,
        payee: "Electric Company",
        amount: Decimal.new("125.50"),
        due_date: ~D[2026-04-01],
        status: "pending"
      }

      assert {:ok, %Bill{} = bill} = Finance.create_bill(attrs)
      assert bill.detected_in_user_id == user.id
      assert bill.payee == "Electric Company"
      assert Decimal.equal?(bill.amount, Decimal.new("125.50"))
      assert bill.due_date == ~D[2026-04-01]
      assert bill.status == "pending"
      assert bill.privacy_tier == :shared
    end

    test "fails with invalid attrs" do
      assert {:error, %Ecto.Changeset{}} = Finance.create_bill(%{})
    end

    test "fails with invalid status", %{user: user} do
      attrs = %{
        detected_in_user_id: user.id,
        payee: "Gas Co",
        amount: Decimal.new("50"),
        status: "invalid_status"
      }

      assert {:error, changeset} = Finance.create_bill(attrs)
      assert errors_on(changeset)[:status]
    end

    test "fails with non-positive amount", %{user: user} do
      attrs = %{
        detected_in_user_id: user.id,
        payee: "Gas Co",
        amount: Decimal.new("-10")
      }

      assert {:error, changeset} = Finance.create_bill(attrs)
      assert errors_on(changeset)[:amount]
    end
  end

  describe "get_bill/1" do
    test "returns a bill by id", %{user: user} do
      {:ok, bill} =
        Finance.create_bill(%{
          detected_in_user_id: user.id,
          payee: "Water Co",
          amount: Decimal.new("45")
        })

      assert Finance.get_bill(bill.id) == bill
    end

    test "returns nil for nonexistent id" do
      assert Finance.get_bill(999_999) == nil
    end
  end

  describe "update_bill/2" do
    test "updates a bill", %{user: user} do
      {:ok, bill} =
        Finance.create_bill(%{
          detected_in_user_id: user.id,
          payee: "Internet Co",
          amount: Decimal.new("79.99")
        })

      assert {:ok, updated} = Finance.update_bill(bill, %{status: "paid"})
      assert updated.status == "paid"
    end
  end

  describe "delete_bill/1" do
    test "deletes a bill", %{user: user} do
      {:ok, bill} =
        Finance.create_bill(%{
          detected_in_user_id: user.id,
          payee: "Phone Co",
          amount: Decimal.new("65")
        })

      assert {:ok, _} = Finance.delete_bill(bill)
      assert Finance.get_bill(bill.id) == nil
    end
  end

  # ── Bills Queries ──────────────────────────────────────────

  describe "list_bills/0" do
    test "lists all bills ordered by due date", %{user: user} do
      {:ok, _} =
        Finance.create_bill(%{
          detected_in_user_id: user.id,
          payee: "Later Bill",
          amount: Decimal.new("100"),
          due_date: ~D[2026-05-01]
        })

      {:ok, _} =
        Finance.create_bill(%{
          detected_in_user_id: user.id,
          payee: "Earlier Bill",
          amount: Decimal.new("50"),
          due_date: ~D[2026-03-15]
        })

      bills = Finance.list_bills()
      assert length(bills) == 2
      assert hd(bills).payee == "Earlier Bill"
    end
  end

  describe "bills_due_soon/1" do
    test "returns pending bills due within range", %{user: user} do
      today = Date.utc_today()

      {:ok, _} =
        Finance.create_bill(%{
          detected_in_user_id: user.id,
          payee: "Due Soon",
          amount: Decimal.new("100"),
          due_date: Date.add(today, 3)
        })

      {:ok, _} =
        Finance.create_bill(%{
          detected_in_user_id: user.id,
          payee: "Due Later",
          amount: Decimal.new("200"),
          due_date: Date.add(today, 30)
        })

      bills = Finance.bills_due_soon(7)
      assert length(bills) == 1
      assert hd(bills).payee == "Due Soon"
    end

    test "excludes paid bills", %{user: user} do
      today = Date.utc_today()

      {:ok, _} =
        Finance.create_bill(%{
          detected_in_user_id: user.id,
          payee: "Paid Bill",
          amount: Decimal.new("100"),
          due_date: Date.add(today, 3),
          status: "paid"
        })

      assert Finance.bills_due_soon(7) == []
    end
  end

  describe "overdue_bills/0" do
    test "returns bills with overdue status", %{user: user} do
      {:ok, _} =
        Finance.create_bill(%{
          detected_in_user_id: user.id,
          payee: "Overdue Bill",
          amount: Decimal.new("100"),
          due_date: Date.add(Date.utc_today(), -5),
          status: "overdue"
        })

      {:ok, _} =
        Finance.create_bill(%{
          detected_in_user_id: user.id,
          payee: "Pending Bill",
          amount: Decimal.new("50"),
          due_date: Date.add(Date.utc_today(), 5)
        })

      overdue = Finance.overdue_bills()
      assert length(overdue) == 1
      assert hd(overdue).payee == "Overdue Bill"
    end
  end

  describe "mark_overdue_bills/0" do
    test "marks pending bills past due as overdue", %{user: user} do
      today = Date.utc_today()

      {:ok, bill} =
        Finance.create_bill(%{
          detected_in_user_id: user.id,
          payee: "Overdue Bill",
          amount: Decimal.new("100"),
          due_date: Date.add(today, -5)
        })

      assert {1, _} = Finance.mark_overdue_bills()
      updated = Finance.get_bill(bill.id)
      assert updated.status == "overdue"
    end
  end

  # ── Subscriptions CRUD ─────────────────────────────────────

  describe "create_subscription/1" do
    test "creates a subscription with valid attrs", %{user: user} do
      attrs = %{
        detected_in_user_id: user.id,
        service_name: "Netflix",
        amount: Decimal.new("15.99"),
        frequency: "monthly"
      }

      assert {:ok, %Subscription{} = sub} = Finance.create_subscription(attrs)
      assert sub.service_name == "Netflix"
      assert Decimal.equal?(sub.amount, Decimal.new("15.99"))
      assert sub.frequency == "monthly"
    end

    test "fails with invalid frequency", %{user: user} do
      attrs = %{
        detected_in_user_id: user.id,
        service_name: "Netflix",
        amount: Decimal.new("15.99"),
        frequency: "weekly"
      }

      assert {:error, changeset} = Finance.create_subscription(attrs)
      assert errors_on(changeset)[:frequency]
    end

    test "enforces unique service_name per user", %{user: user} do
      attrs = %{
        detected_in_user_id: user.id,
        service_name: "Netflix",
        amount: Decimal.new("15.99")
      }

      assert {:ok, _} = Finance.create_subscription(attrs)
      assert {:error, changeset} = Finance.create_subscription(attrs)
      assert errors_on(changeset)[:service_name]
    end
  end

  describe "find_subscription/2" do
    test "finds by service name and user", %{user: user} do
      {:ok, sub} =
        Finance.create_subscription(%{
          detected_in_user_id: user.id,
          service_name: "Spotify",
          amount: Decimal.new("9.99")
        })

      assert Finance.find_subscription("Spotify", user.id).id == sub.id
      assert Finance.find_subscription("Nonexistent", user.id) == nil
    end
  end

  # ── Price Change Detection ─────────────────────────────────

  describe "detect_price_change/2" do
    test "detects when price changed", %{user: user} do
      {:ok, sub} =
        Finance.create_subscription(%{
          detected_in_user_id: user.id,
          service_name: "Netflix",
          amount: Decimal.new("15.00")
        })

      assert {:changed, old, new} = Finance.detect_price_change(sub, Decimal.new("23.00"))
      assert Decimal.equal?(old, Decimal.new("15.00"))
      assert Decimal.equal?(new, Decimal.new("23.00"))
    end

    test "returns unchanged when price is same", %{user: user} do
      {:ok, sub} =
        Finance.create_subscription(%{
          detected_in_user_id: user.id,
          service_name: "Netflix",
          amount: Decimal.new("15.00")
        })

      assert :unchanged = Finance.detect_price_change(sub, Decimal.new("15.00"))
    end
  end

  describe "record_price_change/2" do
    test "records price change in history and updates amount", %{user: user} do
      {:ok, sub} =
        Finance.create_subscription(%{
          detected_in_user_id: user.id,
          service_name: "Netflix",
          amount: Decimal.new("15.00")
        })

      assert {:ok, updated} = Finance.record_price_change(sub, Decimal.new("23.00"))
      assert Decimal.equal?(updated.amount, Decimal.new("23.00"))

      history = Finance.parse_price_history(updated.price_history)
      assert length(history) == 1
      assert hd(history)["amount"] == "15.00"
    end
  end

  describe "parse_price_history/1" do
    test "parses valid JSON" do
      json = ~s([{"amount": "15.00", "date": "2026-01-01"}])
      assert [%{"amount" => "15.00"}] = Finance.parse_price_history(json)
    end

    test "returns empty list for nil" do
      assert Finance.parse_price_history(nil) == []
    end

    test "returns empty list for invalid JSON" do
      assert Finance.parse_price_history("not json") == []
    end
  end
end
