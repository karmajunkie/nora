defmodule Nora.Meals do
  @moduledoc """
  Context module for meal planning and dietary constraint management.

  Provides CRUD operations for meals and dietary constraints.
  Meal data is shared by default (accessible to all household members).
  """

  import Ecto.Query

  alias Nora.Meals.DietaryConstraint
  alias Nora.Meals.GroceryItem
  alias Nora.Meals.Meal
  alias Nora.Repo

  require Logger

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

  # ── Grocery Item CRUD ────────────────────────────────────

  @doc """
  Create a new grocery item.
  """
  @spec create_grocery_item(map()) :: {:ok, GroceryItem.t()} | {:error, Ecto.Changeset.t()}
  def create_grocery_item(attrs) do
    %GroceryItem{}
    |> GroceryItem.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Update a grocery item.
  """
  @spec update_grocery_item(GroceryItem.t(), map()) ::
          {:ok, GroceryItem.t()} | {:error, Ecto.Changeset.t()}
  def update_grocery_item(%GroceryItem{} = item, attrs) do
    item
    |> GroceryItem.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Delete a grocery item.
  """
  @spec delete_grocery_item(GroceryItem.t()) ::
          {:ok, GroceryItem.t()} | {:error, Ecto.Changeset.t()}
  def delete_grocery_item(%GroceryItem{} = item) do
    Repo.delete(item)
  end

  @doc """
  Get a grocery item by ID. Returns nil if not found.
  """
  @spec get_grocery_item(integer()) :: GroceryItem.t() | nil
  def get_grocery_item(id) do
    Repo.get(GroceryItem, id)
  end

  @doc """
  List all grocery items (shared data).
  """
  @spec list_grocery_items() :: [GroceryItem.t()]
  def list_grocery_items do
    GroceryItem
    |> order_by([g], asc: g.ingredient)
    |> Repo.all()
  end

  @doc """
  List only staple items.
  """
  @spec list_staple_items() :: [GroceryItem.t()]
  def list_staple_items do
    GroceryItem
    |> where([g], g.is_staple == true)
    |> order_by([g], asc: g.ingredient)
    |> Repo.all()
  end

  @doc """
  Generate a consolidated grocery list from a list of meals using the LLM.

  Calls the LLM to extract ingredients from meal recipes, deduplicates
  and merges quantities, and includes staple items. Returns the created
  grocery items.
  """
  @spec generate_grocery_list([Meal.t()]) ::
          {:ok, [GroceryItem.t()]} | {:error, term()}
  def generate_grocery_list(meals) do
    prompt = build_grocery_prompt(meals)

    case Nora.LLM.chat(prompt, []) do
      {:ok, response} ->
        parsed_items = parse_grocery_response(response)
        merged_items = merge_duplicate_ingredients(parsed_items)
        created = create_grocery_items_from_parsed(merged_items)
        staples = duplicate_staples()
        {:ok, created ++ staples}

      {:error, reason} ->
        Logger.warning("Failed to generate grocery list: #{inspect(reason)}")
        {:error, reason}
    end
  end

  @doc """
  Rate a meal with a score from 1 to 5.
  """
  @spec rate_meal(Meal.t(), integer()) :: {:ok, Meal.t()} | {:error, Ecto.Changeset.t()}
  def rate_meal(%Meal{} = meal, rating) do
    update_meal(meal, %{rating: rating})
  end

  # ── Private: Grocery Generation ──────────────────────────

  defp build_grocery_prompt(meals) do
    meal_list =
      Enum.map_join(meals, "\n", fn m ->
        "- #{m.recipe_name}#{if m.description, do: " (#{m.description})", else: ""}"
      end)

    """
    Given these meals for the week, list ALL ingredients needed as a grocery list.
    Consolidate duplicates and combine quantities.

    Meals:
    #{meal_list}

    Return ONLY the ingredients, one per line, in this exact format:
    Ingredient name | quantity | unit

    If no specific quantity, use a reasonable default. Combine items that appear
    in multiple recipes into a single line with combined quantity.
    """
  end

  defp parse_grocery_response(response) do
    response
    |> String.split("\n")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(&parse_grocery_line/1)
    |> Enum.reject(&is_nil/1)
  end

  defp parse_grocery_line(line) do
    case String.split(line, "|") do
      [ingredient | rest] ->
        ingredient = String.trim(ingredient)

        if ingredient == "" do
          nil
        else
          {quantity, unit} = parse_quantity_unit(rest)
          %{ingredient: ingredient, quantity: quantity, unit: unit}
        end

      _ ->
        nil
    end
  end

  defp parse_quantity_unit([quantity_str, unit_str | _]) do
    {String.trim(quantity_str), String.trim(unit_str)}
  end

  defp parse_quantity_unit([quantity_str]) do
    {String.trim(quantity_str), nil}
  end

  defp parse_quantity_unit([]) do
    {nil, nil}
  end

  defp merge_duplicate_ingredients(items) do
    items
    |> Enum.group_by(& &1.ingredient)
    |> Enum.map(fn {ingredient, duplicates} ->
      if length(duplicates) > 1 do
        merged_quantity = merge_quantities(duplicates)
        unit = duplicates |> hd() |> Map.get(:unit)
        %{ingredient: ingredient, quantity: merged_quantity, unit: unit}
      else
        hd(duplicates)
      end
    end)
  end

  defp merge_quantities(items) do
    total =
      Enum.reduce(items, 0, fn item, acc ->
        case item.quantity do
          nil -> acc
          q -> acc + parse_number(q)
        end
      end)

    if total == 0, do: nil, else: to_string(trunc(total))
  end

  defp parse_number(str) do
    case Float.parse(str) do
      {num, _} -> num
      :error -> 0
    end
  end

  defp create_grocery_items_from_parsed(items) do
    Enum.reduce(items, [], fn item, acc ->
      case create_grocery_item(item) do
        {:ok, grocery_item} -> [grocery_item | acc]
        {:error, _} -> acc
      end
    end)
    |> Enum.reverse()
  end

  defp duplicate_staples do
    list_staple_items()
    |> Enum.reduce([], fn staple, acc ->
      case create_grocery_item(%{
             ingredient: staple.ingredient,
             quantity: staple.quantity,
             unit: staple.unit,
             store: staple.store
           }) do
        {:ok, item} -> [item | acc]
        {:error, _} -> acc
      end
    end)
    |> Enum.reverse()
  end
end
