defmodule Nora.LifeAdmin do
  @moduledoc """
  Context module for the LifeAdmin Queue.

  A cross-cutting system that all agents feed into. Captures obligations
  that aren't urgent yet but will be — the radar for things that need doing.
  Provides CRUD operations and query helpers for life admin items.
  """

  import Ecto.Query

  alias Nora.LifeAdmin.Item
  alias Nora.Repo

  # ── CRUD ────────────────────────────────────────────────

  @doc """
  Add a new item to the LifeAdmin queue.

  This is the primary entry point for agents to insert obligations.
  """
  @spec add_item(map()) :: {:ok, Item.t()} | {:error, Ecto.Changeset.t()}
  def add_item(attrs) do
    %Item{}
    |> Item.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Get an item by ID. Returns nil if not found.
  """
  @spec get_item(integer()) :: Item.t() | nil
  def get_item(id) do
    Repo.get(Item, id)
  end

  @doc """
  Update an existing item.
  """
  @spec update_item(Item.t(), map()) :: {:ok, Item.t()} | {:error, Ecto.Changeset.t()}
  def update_item(%Item{} = item, attrs) do
    item
    |> Item.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Delete an item.
  """
  @spec delete_item(Item.t()) :: {:ok, Item.t()} | {:error, Ecto.Changeset.t()}
  def delete_item(%Item{} = item) do
    Repo.delete(item)
  end

  @doc """
  Mark an item as completed, setting `completed_at` to the current time.
  """
  @spec complete_item(Item.t()) :: {:ok, Item.t()} | {:error, Ecto.Changeset.t()}
  def complete_item(%Item{} = item) do
    update_item(item, %{status: "completed", completed_at: DateTime.utc_now(:second)})
  end

  # ── Queries ─────────────────────────────────────────────

  @doc """
  List all pending or in-progress items, optionally filtered by assigned user.
  """
  @spec list_active_items(keyword()) :: [Item.t()]
  def list_active_items(opts \\ []) do
    query =
      Item
      |> where([i], i.status in ["pending", "in_progress"])
      |> order_by([i], asc: i.deadline, asc: i.inserted_at)

    query =
      case Keyword.get(opts, :assigned_user_id) do
        nil -> query
        user_id -> where(query, [i], i.assigned_user_id == ^user_id)
      end

    Repo.all(query)
  end

  @doc """
  List all items regardless of status.
  """
  @spec list_all_items() :: [Item.t()]
  def list_all_items do
    Item
    |> order_by([i], desc: i.inserted_at)
    |> Repo.all()
  end

  @doc """
  List items that need nudging: pending/in_progress items with a deadline
  that have an assigned user.
  """
  @spec items_needing_nudge() :: [Item.t()]
  def items_needing_nudge do
    Item
    |> where([i], i.status in ["pending", "in_progress"])
    |> where([i], not is_nil(i.deadline))
    |> where([i], not is_nil(i.assigned_user_id))
    |> order_by([i], asc: i.deadline)
    |> Repo.all()
    |> Repo.preload(:assigned_user)
  end

  @doc """
  Expire items that are past their deadline and still pending.
  """
  @spec expire_overdue_items() :: {integer(), nil}
  def expire_overdue_items do
    now = DateTime.utc_now(:second)

    Item
    |> where([i], i.status == "pending")
    |> where([i], not is_nil(i.deadline))
    |> where([i], i.deadline < ^now)
    |> Repo.update_all(set: [status: "expired"])
  end
end
