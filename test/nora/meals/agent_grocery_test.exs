defmodule Nora.Meals.AgentGroceryTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Meals.Agent, as: MealsAgent

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  # ── Grocery Items via Agent ────────────────────────────────

  describe "create_grocery_item/1" do
    test "creates a grocery item" do
      assert {:ok, item} =
               MealsAgent.create_grocery_item(%{ingredient: "Butter", is_staple: true})

      assert item.ingredient == "Butter"
      assert item.is_staple == true
    end
  end

  describe "list_grocery_items/0" do
    test "lists all grocery items" do
      {:ok, _} = MealsAgent.create_grocery_item(%{ingredient: "Eggs"})
      {:ok, _} = MealsAgent.create_grocery_item(%{ingredient: "Bread"})

      assert {:ok, items} = MealsAgent.list_grocery_items()
      assert length(items) == 2
    end
  end

  describe "check_grocery_item/2" do
    test "checks off a grocery item" do
      {:ok, item} = MealsAgent.create_grocery_item(%{ingredient: "Milk"})

      assert {:ok, updated} = MealsAgent.check_grocery_item(item.id, true)
      assert updated.checked == true
    end

    test "unchecks a grocery item" do
      {:ok, item} = MealsAgent.create_grocery_item(%{ingredient: "Milk"})
      {:ok, _} = MealsAgent.check_grocery_item(item.id, true)

      assert {:ok, updated} = MealsAgent.check_grocery_item(item.id, false)
      assert updated.checked == false
    end

    test "returns error for missing item" do
      assert {:error, :not_found} = MealsAgent.check_grocery_item(-1, true)
    end
  end

  describe "generate_grocery_list/1" do
    test "generates a grocery list from a date range", %{user: user} do
      {:ok, _} =
        MealsAgent.create_meal(user.id, %{
          date: ~D[2026-03-09],
          meal_type: "dinner",
          recipe_name: "Tacos"
        })

      Nora.LLM.MockProvider
      |> expect(:chat, fn prompt, _opts ->
        assert prompt =~ "Tacos"

        {:ok,
         """
         Ground beef | 1 | lb
         Tortillas | 8 | pieces
         Cheese | 1 | cup
         """}
      end)

      assert {:ok, items} = MealsAgent.generate_grocery_list(~D[2026-03-09])
      assert length(items) >= 3
    end
  end

  # ── Meal Rating via Agent ──────────────────────────────────

  describe "rate_meal/2" do
    test "rates a meal via agent", %{user: user} do
      {:ok, meal} =
        MealsAgent.create_meal(user.id, %{
          date: ~D[2026-03-09],
          meal_type: "dinner",
          recipe_name: "Pasta"
        })

      assert {:ok, rated} = MealsAgent.rate_meal(meal.id, 4)
      assert rated.rating == 4
    end

    test "returns error for missing meal" do
      assert {:error, :not_found} = MealsAgent.rate_meal(-1, 5)
    end
  end
end
