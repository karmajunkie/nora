defmodule Nora.Meals.DietaryConstraintTest do
  use Nora.DataCase

  import Nora.AccountsFixtures

  alias Nora.Meals.DietaryConstraint

  setup do
    user = user_fixture()

    {:ok, member} =
      Nora.Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})

    {:ok, user: user, member: member}
  end

  describe "changeset/2" do
    test "valid with user_id", %{user: user} do
      attrs = %{
        user_id: user.id,
        constraint_type: "allergy",
        description: "Peanut allergy"
      }

      changeset = DietaryConstraint.changeset(%DietaryConstraint{}, attrs)
      assert changeset.valid?
    end

    test "valid with family_member_id", %{member: member} do
      attrs = %{
        family_member_id: member.id,
        constraint_type: "preference",
        description: "No mushrooms"
      }

      changeset = DietaryConstraint.changeset(%DietaryConstraint{}, attrs)
      assert changeset.valid?
    end

    test "invalid without owner" do
      attrs = %{constraint_type: "allergy", description: "Peanut allergy"}

      changeset = DietaryConstraint.changeset(%DietaryConstraint{}, attrs)
      refute changeset.valid?
      assert errors_on(changeset).user_id != []
    end

    test "invalid with both user_id and family_member_id", %{user: user, member: member} do
      attrs = %{
        user_id: user.id,
        family_member_id: member.id,
        constraint_type: "allergy",
        description: "Peanut allergy"
      }

      changeset = DietaryConstraint.changeset(%DietaryConstraint{}, attrs)
      refute changeset.valid?
      assert errors_on(changeset).user_id != []
    end

    test "invalid without required fields" do
      changeset = DietaryConstraint.changeset(%DietaryConstraint{}, %{user_id: 1})
      refute changeset.valid?

      errors = errors_on(changeset)
      assert "can't be blank" in errors.constraint_type
      assert "can't be blank" in errors.description
    end

    test "invalid with bad constraint_type", %{user: user} do
      attrs = %{
        user_id: user.id,
        constraint_type: "intolerance",
        description: "Lactose"
      }

      changeset = DietaryConstraint.changeset(%DietaryConstraint{}, attrs)
      refute changeset.valid?
      assert "is invalid" in errors_on(changeset).constraint_type
    end

    test "accepts all valid constraint types", %{user: user} do
      for type <- ~w(allergy preference restriction) do
        attrs = %{
          user_id: user.id,
          constraint_type: type,
          description: "Test constraint"
        }

        changeset = DietaryConstraint.changeset(%DietaryConstraint{}, attrs)
        assert changeset.valid?, "Expected #{type} to be valid"
      end
    end
  end
end
