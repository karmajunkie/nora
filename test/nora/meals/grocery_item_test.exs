defmodule Nora.Meals.GroceryItemTest do
  use Nora.DataCase

  alias Nora.Meals.GroceryItem

  describe "changeset/2" do
    test "valid changeset with required fields" do
      changeset = GroceryItem.changeset(%GroceryItem{}, %{ingredient: "Onions"})
      assert changeset.valid?
    end

    test "valid changeset with all fields" do
      changeset =
        GroceryItem.changeset(%GroceryItem{}, %{
          ingredient: "Chicken breast",
          quantity: "2",
          unit: "lbs",
          checked: false,
          is_staple: false,
          store: "Costco"
        })

      assert changeset.valid?
    end

    test "invalid without ingredient" do
      changeset = GroceryItem.changeset(%GroceryItem{}, %{})
      refute changeset.valid?
      assert %{ingredient: ["can't be blank"]} = errors_on(changeset)
    end

    test "valid staple item without meal_id" do
      changeset =
        GroceryItem.changeset(%GroceryItem{}, %{
          ingredient: "Milk",
          is_staple: true
        })

      assert changeset.valid?
    end

    test "valid meal-linked item with meal_id" do
      changeset =
        GroceryItem.changeset(%GroceryItem{}, %{
          ingredient: "Salmon",
          meal_id: 1
        })

      assert changeset.valid?
    end
  end
end
