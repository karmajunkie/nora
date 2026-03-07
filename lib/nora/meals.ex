defmodule Nora.Meals do
  @moduledoc """
  Context module for meal planning and dietary constraint management.

  Provides CRUD operations for meals and dietary constraints.
  Meal data is shared by default (accessible to all household members).
  """

  import Ecto.Query

  alias Nora.Meals.DietaryConstraint
  alias Nora.Meals.Meal
  alias Nora.Repo

  # ── Meal CRUD ──────────────────────────────────────────────

  @doc """
  Create a new meal.
  """
  @spec create_meal(map()) :: {:ok, Meal.t()} | {:error, Ecto.Changeset.t()}
  def create_meal(attrs) do
    %Meal{}
    |> Meal.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Get a meal by ID. Returns nil if not found.
  """
  @spec get_meal(integer()) :: Meal.t() | nil
  def get_meal(id) do
    Repo.get(Meal, id)
  end

  @doc """
  Update a meal.
  """
  @spec update_meal(Meal.t(), map()) :: {:ok, Meal.t()} | {:error, Ecto.Changeset.t()}
  def update_meal(%Meal{} = meal, attrs) do
    meal
    |> Meal.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Delete a meal.
  """
  @spec delete_meal(Meal.t()) :: {:ok, Meal.t()} | {:error, Ecto.Changeset.t()}
  def delete_meal(%Meal{} = meal) do
    Repo.delete(meal)
  end

  @doc """
  List meals within a date range (inclusive). Shared data — returns all users' meals.
  """
  @spec list_meals_for_date_range(Date.t(), Date.t()) :: [Meal.t()]
  def list_meals_for_date_range(start_date, end_date) do
    Meal
    |> where([m], m.date >= ^start_date and m.date <= ^end_date)
    |> order_by([m], asc: m.date, asc: m.meal_type)
    |> Repo.all()
  end

  @doc """
  List meals for a 7-day period starting from the given date.
  """
  @spec list_meals_for_week(Date.t()) :: [Meal.t()]
  def list_meals_for_week(start_date) do
    end_date = Date.add(start_date, 6)
    list_meals_for_date_range(start_date, end_date)
  end

  # ── Dietary Constraint CRUD ────────────────────────────────

  @doc """
  Create a new dietary constraint.
  """
  @spec create_dietary_constraint(map()) ::
          {:ok, DietaryConstraint.t()} | {:error, Ecto.Changeset.t()}
  def create_dietary_constraint(attrs) do
    %DietaryConstraint{}
    |> DietaryConstraint.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Delete a dietary constraint.
  """
  @spec delete_dietary_constraint(DietaryConstraint.t()) ::
          {:ok, DietaryConstraint.t()} | {:error, Ecto.Changeset.t()}
  def delete_dietary_constraint(%DietaryConstraint{} = constraint) do
    Repo.delete(constraint)
  end

  @doc """
  List all dietary constraints across all users and family members (shared data).
  """
  @spec list_all_dietary_constraints() :: [DietaryConstraint.t()]
  def list_all_dietary_constraints do
    DietaryConstraint
    |> order_by([c], asc: c.constraint_type)
    |> Repo.all()
  end

  @doc """
  List dietary constraints for a specific user.
  """
  @spec list_dietary_constraints_for_user(integer()) :: [DietaryConstraint.t()]
  def list_dietary_constraints_for_user(user_id) do
    DietaryConstraint
    |> where([c], c.user_id == ^user_id)
    |> order_by([c], asc: c.constraint_type)
    |> Repo.all()
  end

  @doc """
  List dietary constraints for a specific family member.
  """
  @spec list_dietary_constraints_for_member(integer()) :: [DietaryConstraint.t()]
  def list_dietary_constraints_for_member(member_id) do
    DietaryConstraint
    |> where([c], c.family_member_id == ^member_id)
    |> order_by([c], asc: c.constraint_type)
    |> Repo.all()
  end
end
