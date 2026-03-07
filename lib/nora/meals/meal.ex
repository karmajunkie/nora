defmodule Nora.Meals.Meal do
  @moduledoc """
  Ecto schema for planned meals.

  Each meal represents a single meal entry (breakfast, lunch, or dinner)
  on a specific date. Meals are shared data by default, accessible to
  all household members. An optional rating (1-5) allows preference
  learning over time.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  @meal_types ~w(breakfast lunch dinner)

  schema "meals" do
    belongs_to :user, User

    field :date, :date
    field :meal_type, :string
    field :recipe_name, :string
    field :description, :string
    field :servings, :integer, default: 4
    field :notes, :string
    field :rating, :integer

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(user_id date meal_type recipe_name)a
  @optional_fields ~w(description servings notes rating)a

  @doc """
  Changeset for creating or updating a meal.

  Validates required fields and ensures meal_type is one of
  breakfast, lunch, or dinner. Rating must be between 1 and 5.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(meal, attrs) do
    meal
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_inclusion(:meal_type, @meal_types)
    |> validate_number(:rating, greater_than_or_equal_to: 1, less_than_or_equal_to: 5)
    |> validate_number(:servings, greater_than: 0)
    |> unique_constraint([:date, :meal_type])
  end
end
