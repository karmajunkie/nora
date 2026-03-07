defmodule Nora.Meals.MealTest do
  use Nora.DataCase

  import Nora.AccountsFixtures

  alias Nora.Meals.Meal

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "changeset/2" do
    test "valid with required fields", %{user: user} do
      attrs = %{
        user_id: user.id,
        date: ~D[2026-03-09],
        meal_type: "dinner",
        recipe_name: "Pasta Primavera"
      }

      changeset = Meal.changeset(%Meal{}, attrs)
      assert changeset.valid?
    end

    test "valid with all fields", %{user: user} do
      attrs = %{
        user_id: user.id,
        date: ~D[2026-03-09],
        meal_type: "dinner",
        recipe_name: "Pasta Primavera",
        description: "Light pasta with seasonal vegetables",
        servings: 6,
        notes: "Use fresh basil",
        rating: 4
      }

      changeset = Meal.changeset(%Meal{}, attrs)
      assert changeset.valid?
    end

    test "invalid without required fields" do
      changeset = Meal.changeset(%Meal{}, %{})
      refute changeset.valid?

      errors = errors_on(changeset)
      assert "can't be blank" in errors.user_id
      assert "can't be blank" in errors.date
      assert "can't be blank" in errors.meal_type
      assert "can't be blank" in errors.recipe_name
    end

    test "invalid with bad meal_type", %{user: user} do
      attrs = %{
        user_id: user.id,
        date: ~D[2026-03-09],
        meal_type: "brunch",
        recipe_name: "Eggs Benedict"
      }

      changeset = Meal.changeset(%Meal{}, attrs)
      refute changeset.valid?
      assert "is invalid" in errors_on(changeset).meal_type
    end

    test "invalid with rating out of range", %{user: user} do
      attrs = %{
        user_id: user.id,
        date: ~D[2026-03-09],
        meal_type: "dinner",
        recipe_name: "Pasta",
        rating: 6
      }

      changeset = Meal.changeset(%Meal{}, attrs)
      refute changeset.valid?
      assert errors_on(changeset).rating != []
    end

    test "invalid with zero servings", %{user: user} do
      attrs = %{
        user_id: user.id,
        date: ~D[2026-03-09],
        meal_type: "dinner",
        recipe_name: "Pasta",
        servings: 0
      }

      changeset = Meal.changeset(%Meal{}, attrs)
      refute changeset.valid?
      assert errors_on(changeset).servings != []
    end

    test "accepts all valid meal types", %{user: user} do
      for type <- ~w(breakfast lunch dinner) do
        attrs = %{
          user_id: user.id,
          date: ~D[2026-03-09],
          meal_type: type,
          recipe_name: "Test Meal"
        }

        changeset = Meal.changeset(%Meal{}, attrs)
        assert changeset.valid?, "Expected #{type} to be valid"
      end
    end
  end
end
