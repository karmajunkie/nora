defmodule Nora.Meals.Agent do
  @moduledoc """
  GenServer agent for the meal planning domain.

  Provides a public API for managing meals, dietary constraints,
  and LLM-powered weekly meal plan generation. Meal plans respect
  all household dietary constraints and are weather-aware when
  the weather service is available.
  """

  use GenServer

  alias Nora.LLM
  alias Nora.Meals

  require Logger

  @day_names ~w(MONDAY TUESDAY WEDNESDAY THURSDAY FRIDAY SATURDAY SUNDAY)

  # ── Public API ──────────────────────────────────────────────

  @doc "Start the Meals Agent."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Create a meal for a user.

  Returns `{:ok, meal}` or `{:error, changeset}`.
  """
  @spec create_meal(integer(), map()) ::
          {:ok, Meals.Meal.t()} | {:error, Ecto.Changeset.t()}
  def create_meal(user_id, attrs) do
    GenServer.call(__MODULE__, {:create_meal, user_id, attrs})
  end

  @doc """
  Get a meal by ID.

  Returns `{:ok, meal}` or `{:error, :not_found}`.
  """
  @spec get_meal(integer()) :: {:ok, Meals.Meal.t()} | {:error, :not_found}
  def get_meal(meal_id) do
    GenServer.call(__MODULE__, {:get_meal, meal_id})
  end

  @doc """
  Update a meal by ID.

  Returns `{:ok, meal}` or `{:error, changeset | :not_found}`.
  """
  @spec update_meal(integer(), map()) ::
          {:ok, Meals.Meal.t()} | {:error, Ecto.Changeset.t() | :not_found}
  def update_meal(meal_id, attrs) do
    GenServer.call(__MODULE__, {:update_meal, meal_id, attrs})
  end

  @doc """
  List meals for a 7-day period starting from the given date.

  Returns `{:ok, meals}`.
  """
  @spec list_meals_for_week(Date.t()) :: {:ok, [Meals.Meal.t()]}
  def list_meals_for_week(start_date) do
    GenServer.call(__MODULE__, {:list_meals_for_week, start_date})
  end

  @doc """
  Add a dietary constraint.

  Returns `{:ok, constraint}` or `{:error, changeset}`.
  """
  @spec add_dietary_constraint(map()) ::
          {:ok, Meals.DietaryConstraint.t()} | {:error, Ecto.Changeset.t()}
  def add_dietary_constraint(attrs) do
    GenServer.call(__MODULE__, {:add_dietary_constraint, attrs})
  end

  @doc """
  List all dietary constraints (shared data).

  Returns `{:ok, constraints}`.
  """
  @spec list_all_dietary_constraints() :: {:ok, [Meals.DietaryConstraint.t()]}
  def list_all_dietary_constraints do
    GenServer.call(__MODULE__, :list_all_dietary_constraints)
  end

  @doc """
  Generate a weekly meal plan starting from the given date using the LLM.

  Respects all household dietary constraints. Returns `{:ok, meals}` with
  the created meal records, or `{:error, reason}` on failure.
  """
  @spec generate_meal_plan(integer(), Date.t()) ::
          {:ok, [Meals.Meal.t()]} | {:error, term()}
  def generate_meal_plan(user_id, start_date) do
    GenServer.call(__MODULE__, {:generate_meal_plan, user_id, start_date}, 30_000)
  end

  @doc """
  Create a grocery item (e.g., a staple).

  Returns `{:ok, item}` or `{:error, changeset}`.
  """
  @spec create_grocery_item(map()) ::
          {:ok, Meals.GroceryItem.t()} | {:error, Ecto.Changeset.t()}
  def create_grocery_item(attrs) do
    GenServer.call(__MODULE__, {:create_grocery_item, attrs})
  end

  @doc """
  List all grocery items (shared data).

  Returns `{:ok, items}`.
  """
  @spec list_grocery_items() :: {:ok, [Meals.GroceryItem.t()]}
  def list_grocery_items do
    GenServer.call(__MODULE__, :list_grocery_items)
  end

  @doc """
  Check or uncheck a grocery item by ID.

  Returns `{:ok, item}` or `{:error, :not_found}`.
  """
  @spec check_grocery_item(integer(), boolean()) ::
          {:ok, Meals.GroceryItem.t()} | {:error, :not_found}
  def check_grocery_item(item_id, checked) do
    GenServer.call(__MODULE__, {:check_grocery_item, item_id, checked})
  end

  @doc """
  Generate a grocery list for meals in a given week (starting from date).

  Uses the LLM to extract ingredients, consolidates duplicates,
  and includes staple items. Returns `{:ok, items}` or `{:error, reason}`.
  """
  @spec generate_grocery_list(Date.t()) ::
          {:ok, [Meals.GroceryItem.t()]} | {:error, term()}
  def generate_grocery_list(start_date) do
    GenServer.call(__MODULE__, {:generate_grocery_list, start_date}, 30_000)
  end

  @doc """
  Rate a meal by ID with a score from 1 to 5.

  Returns `{:ok, meal}` or `{:error, :not_found | changeset}`.
  """
  @spec rate_meal(integer(), integer()) ::
          {:ok, Meals.Meal.t()} | {:error, :not_found | Ecto.Changeset.t()}
  def rate_meal(meal_id, rating) do
    GenServer.call(__MODULE__, {:rate_meal, meal_id, rating})
  end

  # ── Callbacks ───────────────────────────────────────────────

  @impl true
  def init(_opts) do
    {:ok, %{}}
  end

  @impl true
  def handle_call({:create_meal, user_id, attrs}, _from, state) do
    attrs = Map.put(attrs, :user_id, user_id)
    result = Meals.create_meal(attrs)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:get_meal, meal_id}, _from, state) do
    case Meals.get_meal(meal_id) do
      nil -> {:reply, {:error, :not_found}, state}
      meal -> {:reply, {:ok, meal}, state}
    end
  end

  @impl true
  def handle_call({:update_meal, meal_id, attrs}, _from, state) do
    case Meals.get_meal(meal_id) do
      nil -> {:reply, {:error, :not_found}, state}
      meal -> {:reply, Meals.update_meal(meal, attrs), state}
    end
  end

  @impl true
  def handle_call({:list_meals_for_week, start_date}, _from, state) do
    meals = Meals.list_meals_for_week(start_date)
    {:reply, {:ok, meals}, state}
  end

  @impl true
  def handle_call({:add_dietary_constraint, attrs}, _from, state) do
    result = Meals.create_dietary_constraint(attrs)
    {:reply, result, state}
  end

  @impl true
  def handle_call(:list_all_dietary_constraints, _from, state) do
    constraints = Meals.list_all_dietary_constraints()
    {:reply, {:ok, constraints}, state}
  end

  @impl true
  def handle_call({:generate_meal_plan, user_id, start_date}, _from, state) do
    result = do_generate_meal_plan(user_id, start_date)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:create_grocery_item, attrs}, _from, state) do
    result = Meals.create_grocery_item(attrs)
    {:reply, result, state}
  end

  @impl true
  def handle_call(:list_grocery_items, _from, state) do
    items = Meals.list_grocery_items()
    {:reply, {:ok, items}, state}
  end

  @impl true
  def handle_call({:check_grocery_item, item_id, checked}, _from, state) do
    case Meals.get_grocery_item(item_id) do
      nil -> {:reply, {:error, :not_found}, state}
      item -> {:reply, Meals.update_grocery_item(item, %{checked: checked}), state}
    end
  end

  @impl true
  def handle_call({:generate_grocery_list, start_date}, _from, state) do
    meals = Meals.list_meals_for_week(start_date)
    result = Meals.generate_grocery_list(meals)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:rate_meal, meal_id, rating}, _from, state) do
    case Meals.get_meal(meal_id) do
      nil -> {:reply, {:error, :not_found}, state}
      meal -> {:reply, Meals.rate_meal(meal, rating), state}
    end
  end

  # ── Private ─────────────────────────────────────────────────

  defp do_generate_meal_plan(user_id, start_date) do
    constraints = Meals.list_all_dietary_constraints()
    weather_context = get_weather_context()
    prompt = build_meal_plan_prompt(constraints, weather_context)

    case LLM.chat(prompt, []) do
      {:ok, response} ->
        meals = parse_and_create_meals(user_id, start_date, response)
        {:ok, meals}

      {:error, reason} ->
        Logger.warning("Failed to generate meal plan: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp get_weather_context do
    # WeatherService doesn't exist yet (TODO 4.5), return a default
    "No weather data available"
  end

  defp build_meal_plan_prompt(constraints, weather_context) do
    constraint_text = format_constraints(constraints)

    """
    Generate a 7-day meal plan for a family. Each day should have breakfast, lunch, and dinner.

    Dietary constraints to respect:
    #{constraint_text}

    Weather context: #{weather_context}

    For each day (MONDAY through SUNDAY), provide meals in this exact format:
    DAY_NAME
    breakfast: Recipe Name | Brief description
    lunch: Recipe Name | Brief description
    dinner: Recipe Name | Brief description

    Rules:
    - Respect ALL dietary constraints strictly
    - Vary meals across the week (no repeats)
    - Include a mix of cuisines
    - Keep recipes family-friendly
    - On cold/rainy days, suggest heartier comfort meals
    """
  end

  defp format_constraints([]), do: "None specified"

  defp format_constraints(constraints) do
    Enum.map_join(constraints, "\n", fn c -> "- #{c.constraint_type}: #{c.description}" end)
  end

  defp parse_and_create_meals(user_id, start_date, response) do
    response
    |> parse_meal_plan_response(start_date)
    |> Enum.reduce([], fn {date, meal_type, recipe_name, description}, acc ->
      case Meals.create_meal(%{
             user_id: user_id,
             date: date,
             meal_type: meal_type,
             recipe_name: recipe_name,
             description: description
           }) do
        {:ok, meal} ->
          [meal | acc]

        {:error, changeset} ->
          Logger.warning("Failed to create meal: #{inspect(changeset.errors)}")
          acc
      end
    end)
    |> Enum.reverse()
  end

  defp parse_meal_plan_response(response, start_date) do
    lines =
      response
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    {meals, _} =
      Enum.reduce(lines, {[], nil}, fn line, {meals, current_day_index} ->
        cond do
          day_index = find_day_index(line) ->
            {meals, day_index}

          current_day_index && String.contains?(line, ":") ->
            accumulate_meal(line, start_date, current_day_index, meals)

          true ->
            {meals, current_day_index}
        end
      end)

    Enum.reverse(meals)
  end

  defp accumulate_meal(line, start_date, current_day_index, meals) do
    case parse_meal_line(line, start_date, current_day_index) do
      nil -> {meals, current_day_index}
      meal_tuple -> {[meal_tuple | meals], current_day_index}
    end
  end

  defp find_day_index(line) do
    upper = String.upcase(line)

    Enum.find_index(@day_names, fn day ->
      String.starts_with?(upper, day)
    end)
  end

  defp parse_meal_line(line, start_date, day_index) do
    case String.split(line, ":", parts: 2) do
      [type_str, rest] ->
        meal_type = type_str |> String.trim() |> String.downcase()

        if meal_type in ~w(breakfast lunch dinner) do
          {recipe_name, description} = parse_recipe(String.trim(rest))
          date = Date.add(start_date, day_index)
          {date, meal_type, recipe_name, description}
        end

      _ ->
        nil
    end
  end

  defp parse_recipe(text) do
    case String.split(text, "|", parts: 2) do
      [name, desc] -> {String.trim(name), String.trim(desc)}
      [name] -> {String.trim(name), nil}
    end
  end
end
