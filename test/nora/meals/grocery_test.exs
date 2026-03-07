defmodule Nora.Meals.GroceryTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Meals

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  # ── Grocery Item CRUD ─────────────────────────────────────

  describe "create_grocery_item/1" do
    test "creates a grocery item with valid attrs" do
      assert {:ok, item} =
               Meals.create_grocery_item(%{ingredient: "Onions", quantity: "2", unit: "large"})

      assert item.ingredient == "Onions"
      assert item.quantity == "2"
      assert item.unit == "large"
      assert item.checked == false
      assert item.is_staple == false
    end

    test "creates a staple item" do
      assert {:ok, item} =
               Meals.create_grocery_item(%{ingredient: "Milk", is_staple: true})

      assert item.is_staple == true
    end

    test "creates a meal-linked item", %{user: user} do
      {:ok, meal} =
        Meals.create_meal(%{
          user_id: user.id,
          date: ~D[2026-03-09],
          meal_type: "dinner",
          recipe_name: "Pasta"
        })

      assert {:ok, item} =
               Meals.create_grocery_item(%{
                 ingredient: "Pasta",
                 meal_id: meal.id,
                 quantity: "1",
                 unit: "box"
               })

      assert item.meal_id == meal.id
    end

    test "returns error without ingredient" do
      assert {:error, changeset} = Meals.create_grocery_item(%{})
      assert %{ingredient: ["can't be blank"]} = errors_on(changeset)
    end
  end

  describe "update_grocery_item/2" do
    test "checks off a grocery item" do
      {:ok, item} = Meals.create_grocery_item(%{ingredient: "Eggs"})

      assert {:ok, updated} = Meals.update_grocery_item(item, %{checked: true})
      assert updated.checked == true
    end
  end

  describe "list_grocery_items/0" do
    test "lists all grocery items" do
      {:ok, _} = Meals.create_grocery_item(%{ingredient: "Eggs"})
      {:ok, _} = Meals.create_grocery_item(%{ingredient: "Milk"})

      items = Meals.list_grocery_items()
      assert length(items) == 2
    end
  end

  describe "list_staple_items/0" do
    test "lists only staple items" do
      {:ok, _} = Meals.create_grocery_item(%{ingredient: "Milk", is_staple: true})
      {:ok, _} = Meals.create_grocery_item(%{ingredient: "Bread", is_staple: true})
      {:ok, _} = Meals.create_grocery_item(%{ingredient: "Salmon", is_staple: false})

      staples = Meals.list_staple_items()
      assert length(staples) == 2
      assert Enum.all?(staples, & &1.is_staple)
    end
  end

  describe "delete_grocery_item/1" do
    test "deletes a grocery item" do
      {:ok, item} = Meals.create_grocery_item(%{ingredient: "Eggs"})
      assert {:ok, _} = Meals.delete_grocery_item(item)
      assert Meals.list_grocery_items() == []
    end
  end

  # ── Grocery List Generation from Meals ─────────────────────

  describe "generate_grocery_list/2" do
    test "generates grocery items from a meal plan via LLM", %{user: user} do
      {:ok, meal1} =
        Meals.create_meal(%{
          user_id: user.id,
          date: ~D[2026-03-09],
          meal_type: "dinner",
          recipe_name: "Baked Salmon"
        })

      {:ok, meal2} =
        Meals.create_meal(%{
          user_id: user.id,
          date: ~D[2026-03-10],
          meal_type: "dinner",
          recipe_name: "Chicken Stir-fry"
        })

      Nora.LLM.MockProvider
      |> expect(:chat, fn prompt, _opts ->
        assert prompt =~ "Baked Salmon"
        assert prompt =~ "Chicken Stir-fry"

        {:ok,
         """
         Salmon fillet | 2 | lbs
         Lemon | 3 | pieces
         Chicken breast | 1.5 | lbs
         Soy sauce | 3 | tbsp
         Onions | 2 | large
         """}
      end)

      meals = [meal1, meal2]
      assert {:ok, items} = Meals.generate_grocery_list(meals)
      assert length(items) == 5
    end

    test "includes staple items in generated list", %{user: user} do
      {:ok, _} = Meals.create_grocery_item(%{ingredient: "Milk", is_staple: true})
      {:ok, _} = Meals.create_grocery_item(%{ingredient: "Eggs", is_staple: true})

      {:ok, meal} =
        Meals.create_meal(%{
          user_id: user.id,
          date: ~D[2026-03-09],
          meal_type: "dinner",
          recipe_name: "Simple Toast"
        })

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok,
         """
         Bread | 1 | loaf
         Butter | 1 | stick
         """}
      end)

      assert {:ok, items} = Meals.generate_grocery_list([meal])
      # 2 from LLM + 2 staples
      assert length(items) == 4
      assert Enum.any?(items, &(&1.ingredient == "Milk"))
      assert Enum.any?(items, &(&1.ingredient == "Eggs"))
    end

    test "consolidates duplicate ingredients across meals", %{user: user} do
      {:ok, meal1} =
        Meals.create_meal(%{
          user_id: user.id,
          date: ~D[2026-03-09],
          meal_type: "lunch",
          recipe_name: "Soup"
        })

      {:ok, meal2} =
        Meals.create_meal(%{
          user_id: user.id,
          date: ~D[2026-03-10],
          meal_type: "dinner",
          recipe_name: "Stew"
        })

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok,
         """
         Onions | 1 | large
         Carrots | 2 | medium
         Onions | 2 | large
         Potatoes | 3 | medium
         """}
      end)

      assert {:ok, items} = Meals.generate_grocery_list([meal1, meal2])
      # Onions should be merged: 1 + 2 = 3
      onion_items = Enum.filter(items, &(&1.ingredient == "Onions"))
      assert length(onion_items) == 1
      assert hd(onion_items).quantity == "3"
    end

    test "handles LLM failure gracefully", %{user: user} do
      {:ok, meal} =
        Meals.create_meal(%{
          user_id: user.id,
          date: ~D[2026-03-09],
          meal_type: "dinner",
          recipe_name: "Something"
        })

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:error, :api_unavailable}
      end)

      assert {:error, :api_unavailable} = Meals.generate_grocery_list([meal])
    end
  end

  # ── Meal Rating ────────────────────────────────────────────

  describe "rate_meal/2" do
    test "stores a meal rating", %{user: user} do
      {:ok, meal} =
        Meals.create_meal(%{
          user_id: user.id,
          date: ~D[2026-03-09],
          meal_type: "dinner",
          recipe_name: "Pasta"
        })

      assert {:ok, rated} = Meals.rate_meal(meal, 4)
      assert rated.rating == 4
    end

    test "rejects invalid rating", %{user: user} do
      {:ok, meal} =
        Meals.create_meal(%{
          user_id: user.id,
          date: ~D[2026-03-09],
          meal_type: "dinner",
          recipe_name: "Pasta"
        })

      assert {:error, changeset} = Meals.rate_meal(meal, 6)
      assert %{rating: _} = errors_on(changeset)
    end

    test "rating is accessible after storing", %{user: user} do
      {:ok, meal} =
        Meals.create_meal(%{
          user_id: user.id,
          date: ~D[2026-03-09],
          meal_type: "dinner",
          recipe_name: "Pasta"
        })

      {:ok, _} = Meals.rate_meal(meal, 5)
      rated = Meals.get_meal(meal.id)
      assert rated.rating == 5
    end
  end
end
