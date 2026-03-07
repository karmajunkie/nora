defmodule Nora.MealsTest do
  use Nora.DataCase

  import Nora.AccountsFixtures

  alias Nora.Meals

  setup do
    user = user_fixture()

    {:ok, member} =
      Nora.Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})

    {:ok, user: user, member: member}
  end

  # ── Meal CRUD ──────────────────────────────────────────────

  describe "create_meal/1" do
    test "creates a meal with valid attrs", %{user: user} do
      attrs = %{
        user_id: user.id,
        date: ~D[2026-03-09],
        meal_type: "dinner",
        recipe_name: "Pasta Primavera"
      }

      assert {:ok, meal} = Meals.create_meal(attrs)
      assert meal.recipe_name == "Pasta Primavera"
      assert meal.date == ~D[2026-03-09]
      assert meal.meal_type == "dinner"
    end

    test "fails with invalid attrs" do
      assert {:error, changeset} = Meals.create_meal(%{})
      refute changeset.valid?
    end
  end

  describe "get_meal/1" do
    test "returns a meal by ID", %{user: user} do
      {:ok, meal} =
        Meals.create_meal(%{
          user_id: user.id,
          date: ~D[2026-03-09],
          meal_type: "dinner",
          recipe_name: "Pasta"
        })

      assert fetched = Meals.get_meal(meal.id)
      assert fetched.id == meal.id
    end

    test "returns nil for missing ID" do
      assert Meals.get_meal(-1) == nil
    end
  end

  describe "update_meal/2" do
    test "updates a meal", %{user: user} do
      {:ok, meal} =
        Meals.create_meal(%{
          user_id: user.id,
          date: ~D[2026-03-09],
          meal_type: "dinner",
          recipe_name: "Pasta"
        })

      assert {:ok, updated} = Meals.update_meal(meal, %{recipe_name: "Updated Pasta"})
      assert updated.recipe_name == "Updated Pasta"
    end
  end

  describe "list_meals_for_date_range/2" do
    test "returns meals within a date range", %{user: user} do
      for {date, type} <- [
            {~D[2026-03-09], "breakfast"},
            {~D[2026-03-09], "dinner"},
            {~D[2026-03-10], "lunch"}
          ] do
        Meals.create_meal(%{
          user_id: user.id,
          date: date,
          meal_type: type,
          recipe_name: "Meal on #{date} #{type}"
        })
      end

      meals = Meals.list_meals_for_date_range(~D[2026-03-09], ~D[2026-03-09])
      assert length(meals) == 2

      meals = Meals.list_meals_for_date_range(~D[2026-03-09], ~D[2026-03-10])
      assert length(meals) == 3
    end

    test "returns empty list when no meals in range", %{user: _user} do
      meals = Meals.list_meals_for_date_range(~D[2099-01-01], ~D[2099-12-31])
      assert meals == []
    end
  end

  describe "list_meals_for_week/1" do
    test "returns meals for a 7-day period starting from given date", %{user: user} do
      # Create meals on Monday and Friday of the same week
      Meals.create_meal(%{
        user_id: user.id,
        date: ~D[2026-03-09],
        meal_type: "dinner",
        recipe_name: "Monday Dinner"
      })

      Meals.create_meal(%{
        user_id: user.id,
        date: ~D[2026-03-13],
        meal_type: "dinner",
        recipe_name: "Friday Dinner"
      })

      # Outside the week
      Meals.create_meal(%{
        user_id: user.id,
        date: ~D[2026-03-16],
        meal_type: "dinner",
        recipe_name: "Next Monday Dinner"
      })

      meals = Meals.list_meals_for_week(~D[2026-03-09])
      assert length(meals) == 2
    end
  end

  # ── Dietary Constraint CRUD ────────────────────────────────

  describe "create_dietary_constraint/1" do
    test "creates a constraint for a user", %{user: user} do
      attrs = %{
        user_id: user.id,
        constraint_type: "allergy",
        description: "Peanut allergy"
      }

      assert {:ok, constraint} = Meals.create_dietary_constraint(attrs)
      assert constraint.description == "Peanut allergy"
      assert constraint.constraint_type == "allergy"
    end

    test "creates a constraint for a family member", %{member: member} do
      attrs = %{
        family_member_id: member.id,
        constraint_type: "restriction",
        description: "Vegetarian"
      }

      assert {:ok, constraint} = Meals.create_dietary_constraint(attrs)
      assert constraint.family_member_id == member.id
    end
  end

  describe "list_all_dietary_constraints/0" do
    test "lists all constraints (shared data)", %{user: user, member: member} do
      Meals.create_dietary_constraint(%{
        user_id: user.id,
        constraint_type: "allergy",
        description: "Peanut allergy"
      })

      Meals.create_dietary_constraint(%{
        family_member_id: member.id,
        constraint_type: "restriction",
        description: "No dairy"
      })

      constraints = Meals.list_all_dietary_constraints()
      assert length(constraints) == 2
    end
  end

  describe "list_dietary_constraints_for_user/1" do
    test "lists constraints for a specific user", %{user: user} do
      Meals.create_dietary_constraint(%{
        user_id: user.id,
        constraint_type: "allergy",
        description: "Peanut allergy"
      })

      other = user_fixture()

      Meals.create_dietary_constraint(%{
        user_id: other.id,
        constraint_type: "preference",
        description: "No spicy food"
      })

      constraints = Meals.list_dietary_constraints_for_user(user.id)
      assert length(constraints) == 1
      assert hd(constraints).description == "Peanut allergy"
    end
  end

  describe "list_dietary_constraints_for_member/1" do
    test "lists constraints for a family member", %{member: member} do
      Meals.create_dietary_constraint(%{
        family_member_id: member.id,
        constraint_type: "restriction",
        description: "Vegetarian"
      })

      constraints = Meals.list_dietary_constraints_for_member(member.id)
      assert length(constraints) == 1
      assert hd(constraints).description == "Vegetarian"
    end
  end

  describe "delete_dietary_constraint/1" do
    test "deletes a constraint", %{user: user} do
      {:ok, constraint} =
        Meals.create_dietary_constraint(%{
          user_id: user.id,
          constraint_type: "allergy",
          description: "Peanut allergy"
        })

      assert {:ok, _} = Meals.delete_dietary_constraint(constraint)
      assert Meals.list_dietary_constraints_for_user(user.id) == []
    end
  end

  # ── Meal Accessibility (Shared Data) ───────────────────────

  describe "shared data accessibility" do
    test "meals from one user are visible to all via list functions", %{user: user} do
      other = user_fixture()

      Meals.create_meal(%{
        user_id: user.id,
        date: ~D[2026-03-09],
        meal_type: "dinner",
        recipe_name: "Shared Pasta"
      })

      Meals.create_meal(%{
        user_id: other.id,
        date: ~D[2026-03-10],
        meal_type: "lunch",
        recipe_name: "Shared Salad"
      })

      # Both meals should appear in date range query (shared data)
      meals = Meals.list_meals_for_date_range(~D[2026-03-09], ~D[2026-03-10])
      assert length(meals) == 2
    end
  end
end
