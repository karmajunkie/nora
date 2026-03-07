defmodule Nora.Meals.GroceryItem do
  @moduledoc """
  Ecto schema for grocery list items.

  Items can be linked to a specific meal (auto-generated from meal plan)
  or exist as standalone staples that are always added to grocery runs.
  Grocery items are shared data, accessible to all household members.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Meals.Meal

  @type t :: %__MODULE__{}

  schema "grocery_items" do
    belongs_to :meal, Meal

    field :ingredient, :string
    field :quantity, :string
    field :unit, :string
    field :checked, :boolean, default: false
    field :is_staple, :boolean, default: false
    field :store, :string

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(ingredient)a
  @optional_fields ~w(meal_id quantity unit checked is_staple store)a

  @doc """
  Changeset for creating or updating a grocery item.

  Only `ingredient` is required. Items may optionally link to a meal
  and specify quantity, unit, store, and staple status.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(grocery_item, attrs) do
    grocery_item
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> foreign_key_constraint(:meal_id)
  end
end
