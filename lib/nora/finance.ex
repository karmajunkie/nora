defmodule Nora.Finance do
  @moduledoc """
  Context module for finance management.

  Provides CRUD operations and query helpers for bills and subscriptions.
  Bills are shared data visible to all household users regardless of
  which inbox detected them.
  """

  import Ecto.Query

  alias Nora.Finance.Bill
  alias Nora.Finance.Subscription
  alias Nora.Repo

  # ── Bills CRUD ─────────────────────────────────────────────

  @doc """
  Create a new bill.
  """
  @spec create_bill(map()) :: {:ok, Bill.t()} | {:error, Ecto.Changeset.t()}
  def create_bill(attrs) do
    %Bill{}
    |> Bill.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Get a bill by ID. Returns nil if not found.
  """
  @spec get_bill(integer()) :: Bill.t() | nil
  def get_bill(id) do
    Repo.get(Bill, id)
  end

  @doc """
  Update an existing bill.
  """
  @spec update_bill(Bill.t(), map()) :: {:ok, Bill.t()} | {:error, Ecto.Changeset.t()}
  def update_bill(%Bill{} = bill, attrs) do
    bill
    |> Bill.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Delete a bill.
  """
  @spec delete_bill(Bill.t()) :: {:ok, Bill.t()} | {:error, Ecto.Changeset.t()}
  def delete_bill(%Bill{} = bill) do
    Repo.delete(bill)
  end

  # ── Bills Queries ──────────────────────────────────────────

  @doc """
  List all bills (shared data — visible to all users).
  """
  @spec list_bills() :: [Bill.t()]
  def list_bills do
    Bill
    |> order_by([b], asc: b.due_date, asc: b.inserted_at)
    |> Repo.all()
  end

  @doc """
  List bills due within the given number of days from today.
  """
  @spec bills_due_soon(integer()) :: [Bill.t()]
  def bills_due_soon(within_days) do
    today = Date.utc_today()
    cutoff = Date.add(today, within_days)

    Bill
    |> where([b], b.status == "pending")
    |> where([b], not is_nil(b.due_date))
    |> where([b], b.due_date >= ^today and b.due_date <= ^cutoff)
    |> order_by([b], asc: b.due_date)
    |> Repo.all()
  end

  @doc """
  List overdue bills (bills with status "overdue").
  """
  @spec overdue_bills() :: [Bill.t()]
  def overdue_bills do
    Bill
    |> where([b], b.status == "overdue")
    |> order_by([b], asc: b.due_date)
    |> Repo.all()
  end

  @doc """
  Mark overdue bills by updating their status.

  Returns the number of bills updated.
  """
  @spec mark_overdue_bills() :: {integer(), nil}
  def mark_overdue_bills do
    today = Date.utc_today()

    Bill
    |> where([b], b.status == "pending")
    |> where([b], not is_nil(b.due_date))
    |> where([b], b.due_date < ^today)
    |> Repo.update_all(set: [status: "overdue"])
  end

  # ── Subscriptions CRUD ─────────────────────────────────────

  @doc """
  Create a new subscription.
  """
  @spec create_subscription(map()) :: {:ok, Subscription.t()} | {:error, Ecto.Changeset.t()}
  def create_subscription(attrs) do
    %Subscription{}
    |> Subscription.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Get a subscription by ID. Returns nil if not found.
  """
  @spec get_subscription(integer()) :: Subscription.t() | nil
  def get_subscription(id) do
    Repo.get(Subscription, id)
  end

  @doc """
  Update an existing subscription.
  """
  @spec update_subscription(Subscription.t(), map()) ::
          {:ok, Subscription.t()} | {:error, Ecto.Changeset.t()}
  def update_subscription(%Subscription{} = sub, attrs) do
    sub
    |> Subscription.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Delete a subscription.
  """
  @spec delete_subscription(Subscription.t()) ::
          {:ok, Subscription.t()} | {:error, Ecto.Changeset.t()}
  def delete_subscription(%Subscription{} = sub) do
    Repo.delete(sub)
  end

  # ── Subscriptions Queries ──────────────────────────────────

  @doc """
  List all subscriptions.
  """
  @spec list_subscriptions() :: [Subscription.t()]
  def list_subscriptions do
    Subscription
    |> order_by([s], asc: s.next_renewal_date)
    |> Repo.all()
  end

  @doc """
  Find a subscription by service name and user.
  """
  @spec find_subscription(String.t(), integer()) :: Subscription.t() | nil
  def find_subscription(service_name, user_id) do
    Subscription
    |> where([s], s.service_name == ^service_name and s.detected_in_user_id == ^user_id)
    |> Repo.one()
  end

  @doc """
  Detect price changes for a subscription.

  Compares the current amount against the last entry in price_history.
  Returns `{:changed, old_amount, new_amount}` if different,
  or `:unchanged` if the same or no history exists.
  """
  @spec detect_price_change(Subscription.t(), Decimal.t()) ::
          {:changed, Decimal.t(), Decimal.t()} | :unchanged
  def detect_price_change(%Subscription{} = sub, new_amount) do
    if Decimal.equal?(sub.amount, new_amount) do
      :unchanged
    else
      {:changed, sub.amount, new_amount}
    end
  end

  @doc """
  Record a price change in the subscription's history and update the amount.
  """
  @spec record_price_change(Subscription.t(), Decimal.t()) ::
          {:ok, Subscription.t()} | {:error, Ecto.Changeset.t()}
  def record_price_change(%Subscription{} = sub, new_amount) do
    history = parse_price_history(sub.price_history)

    entry = %{
      "amount" => Decimal.to_string(sub.amount),
      "date" => Date.to_iso8601(Date.utc_today())
    }

    new_history = Jason.encode!(history ++ [entry])

    update_subscription(sub, %{amount: new_amount, price_history: new_history})
  end

  @doc """
  Parse the JSON price history string into a list of maps.
  """
  @spec parse_price_history(String.t() | nil) :: [map()]
  def parse_price_history(nil), do: []

  def parse_price_history(json) do
    case Jason.decode(json) do
      {:ok, list} when is_list(list) -> list
      _ -> []
    end
  end
end
