defmodule Nora.Meals.AgentTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Meals.Agent, as: MealsAgent

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()

    {:ok, member} =
      Nora.Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})

    {:ok, user: user, member: member}
  end

  # ── Meal CRUD via Agent ────────────────────────────────────

  describe "create_meal/2" do
    test "creates a meal", %{user: user} do
      attrs = %{
        date: ~D[2026-03-09],
        meal_type: "dinner",
        recipe_name: "Pasta Primavera"
      }

      assert {:ok, meal} = MealsAgent.create_meal(user.id, attrs)
      assert meal.recipe_name == "Pasta Primavera"
      assert meal.user_id == user.id
    end
  end

  describe "list_meals_for_week/1" do
    test "lists meals for a week", %{user: user} do
      {:ok, _} =
        MealsAgent.create_meal(user.id, %{
          date: ~D[2026-03-09],
          meal_type: "dinner",
          recipe_name: "Monday Dinner"
        })

      assert {:ok, meals} = MealsAgent.list_meals_for_week(~D[2026-03-09])
      assert length(meals) == 1
    end
  end

  describe "update_meal/2" do
    test "updates a meal", %{user: user} do
      {:ok, meal} =
        MealsAgent.create_meal(user.id, %{
          date: ~D[2026-03-09],
          meal_type: "dinner",
          recipe_name: "Pasta"
        })

      assert {:ok, updated} = MealsAgent.update_meal(meal.id, %{rating: 5})
      assert updated.rating == 5
    end

    test "returns error for missing meal" do
      assert {:error, :not_found} = MealsAgent.update_meal(-1, %{rating: 5})
    end
  end

  describe "get_meal/1" do
    test "gets a meal by ID", %{user: user} do
      {:ok, meal} =
        MealsAgent.create_meal(user.id, %{
          date: ~D[2026-03-09],
          meal_type: "dinner",
          recipe_name: "Pasta"
        })

      assert {:ok, fetched} = MealsAgent.get_meal(meal.id)
      assert fetched.id == meal.id
    end

    test "returns error for missing meal" do
      assert {:error, :not_found} = MealsAgent.get_meal(-1)
    end
  end

  # ── Dietary Constraints via Agent ──────────────────────────

  describe "add_dietary_constraint/1" do
    test "adds a constraint for a user", %{user: user} do
      attrs = %{
        user_id: user.id,
        constraint_type: "allergy",
        description: "Peanut allergy"
      }

      assert {:ok, constraint} = MealsAgent.add_dietary_constraint(attrs)
      assert constraint.description == "Peanut allergy"
    end

    test "adds a constraint for a family member", %{member: member} do
      attrs = %{
        family_member_id: member.id,
        constraint_type: "restriction",
        description: "Vegetarian"
      }

      assert {:ok, constraint} = MealsAgent.add_dietary_constraint(attrs)
      assert constraint.family_member_id == member.id
    end
  end

  describe "list_all_dietary_constraints/0" do
    test "lists all constraints (shared data)", %{user: user, member: member} do
      MealsAgent.add_dietary_constraint(%{
        user_id: user.id,
        constraint_type: "allergy",
        description: "Peanut allergy"
      })

      MealsAgent.add_dietary_constraint(%{
        family_member_id: member.id,
        constraint_type: "restriction",
        description: "No dairy"
      })

      assert {:ok, constraints} = MealsAgent.list_all_dietary_constraints()
      assert length(constraints) == 2
    end
  end

  # ── Meal Plan Generation ───────────────────────────────────

  describe "generate_meal_plan/2" do
    test "generates a weekly meal plan via LLM respecting dietary constraints", %{user: user} do
      # Set up dietary constraints
      MealsAgent.add_dietary_constraint(%{
        user_id: user.id,
        constraint_type: "allergy",
        description: "Peanut allergy"
      })

      # Mock LLM to return a structured meal plan
      Nora.LLM.MockProvider
      |> expect(:chat, fn prompt, _opts ->
        assert prompt =~ "Peanut allergy"

        {:ok,
         """
         MONDAY
         breakfast: Oatmeal with berries | A hearty bowl of steel-cut oats with mixed berries
         lunch: Grilled chicken salad | Fresh greens with grilled chicken breast
         dinner: Baked salmon with quinoa | Oven-baked salmon with herb quinoa

         TUESDAY
         breakfast: Greek yogurt parfait | Layers of yogurt, granola, and fruit
         lunch: Turkey wrap | Whole wheat wrap with turkey and veggies
         dinner: Vegetable stir-fry | Mixed vegetables with tofu in soy sauce

         WEDNESDAY
         breakfast: Smoothie bowl | Blended fruit topped with granola
         lunch: Minestrone soup | Classic Italian vegetable soup
         dinner: Chicken tikka masala | Tender chicken in creamy tomato sauce

         THURSDAY
         breakfast: Avocado toast | Whole grain toast with mashed avocado
         lunch: Caesar salad | Romaine lettuce with Caesar dressing
         dinner: Beef tacos | Seasoned ground beef in corn tortillas

         FRIDAY
         breakfast: Pancakes | Fluffy buttermilk pancakes with maple syrup
         lunch: Tuna sandwich | Albacore tuna salad on sourdough
         dinner: Pizza night | Homemade margherita pizza

         SATURDAY
         breakfast: French toast | Classic French toast with cinnamon
         lunch: Grilled cheese and tomato soup | Comfort food classic
         dinner: Roast chicken | Whole roasted chicken with root vegetables

         SUNDAY
         breakfast: Eggs Benedict | Poached eggs with hollandaise
         lunch: Buddha bowl | Grain bowl with roasted vegetables
         dinner: Lasagna | Layered pasta with meat sauce and ricotta
         """}
      end)

      start_date = ~D[2026-03-09]
      assert {:ok, meals} = MealsAgent.generate_meal_plan(user.id, start_date)
      assert length(meals) == 21
    end

    test "handles LLM failure gracefully", %{user: user} do
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:error, :api_unavailable}
      end)

      assert {:error, :api_unavailable} = MealsAgent.generate_meal_plan(user.id, ~D[2026-03-09])
    end
  end
end
