defmodule Nora.Preferences.PreferenceTest do
  use Nora.DataCase

  alias Nora.Preferences.Preference

  import Nora.AccountsFixtures

  describe "changeset/2" do
    setup do
      user = user_fixture()
      %{user: user}
    end

    test "valid changeset with all required fields", %{user: user} do
      attrs = %{
        user_id: user.id,
        category: "meals",
        key: "dietary_restriction",
        value: "vegetarian"
      }

      changeset = Preference.changeset(%Preference{}, attrs)
      assert changeset.valid?
    end

    test "valid changeset with optional confidence field", %{user: user} do
      attrs = %{
        user_id: user.id,
        category: "calendar",
        key: "preferred_meeting_time",
        value: "morning",
        confidence: 0.85
      }

      changeset = Preference.changeset(%Preference{}, attrs)
      assert changeset.valid?
    end

    test "defaults confidence to 1.0", %{user: user} do
      attrs = %{
        user_id: user.id,
        category: "meals",
        key: "favorite_cuisine",
        value: "Italian"
      }

      changeset = Preference.changeset(%Preference{}, attrs)
      assert Ecto.Changeset.get_field(changeset, :confidence) == 1.0
    end

    test "requires user_id" do
      attrs = %{category: "meals", key: "dietary_restriction", value: "vegan"}
      changeset = Preference.changeset(%Preference{}, attrs)
      assert %{user_id: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires category", %{user: user} do
      attrs = %{user_id: user.id, key: "something", value: "value"}
      changeset = Preference.changeset(%Preference{}, attrs)
      assert %{category: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires key", %{user: user} do
      attrs = %{user_id: user.id, category: "meals", value: "value"}
      changeset = Preference.changeset(%Preference{}, attrs)
      assert %{key: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires value", %{user: user} do
      attrs = %{user_id: user.id, category: "meals", key: "something"}
      changeset = Preference.changeset(%Preference{}, attrs)
      assert %{value: ["can't be blank"]} = errors_on(changeset)
    end

    test "validates confidence is between 0.0 and 1.0", %{user: user} do
      base_attrs = %{user_id: user.id, category: "meals", key: "k", value: "v"}

      changeset = Preference.changeset(%Preference{}, Map.put(base_attrs, :confidence, -0.1))
      assert %{confidence: [_]} = errors_on(changeset)

      changeset = Preference.changeset(%Preference{}, Map.put(base_attrs, :confidence, 1.1))
      assert %{confidence: [_]} = errors_on(changeset)

      changeset = Preference.changeset(%Preference{}, Map.put(base_attrs, :confidence, 0.5))
      assert changeset.valid?
    end
  end

  describe "persistence" do
    setup do
      user = user_fixture()
      %{user: user}
    end

    test "inserts a preference with valid data", %{user: user} do
      attrs = %{
        user_id: user.id,
        category: "meals",
        key: "dietary_restriction",
        value: "gluten-free",
        confidence: 0.9
      }

      assert {:ok, preference} =
               %Preference{}
               |> Preference.changeset(attrs)
               |> Repo.insert()

      assert preference.user_id == user.id
      assert preference.category == "meals"
      assert preference.key == "dietary_restriction"
      assert preference.value == "gluten-free"
      assert preference.confidence == 0.9
    end

    test "enforces unique constraint on user_id + category + key", %{user: user} do
      attrs = %{
        user_id: user.id,
        category: "meals",
        key: "dietary_restriction",
        value: "vegetarian"
      }

      assert {:ok, _} =
               %Preference{}
               |> Preference.changeset(attrs)
               |> Repo.insert()

      assert {:error, changeset} =
               %Preference{}
               |> Preference.changeset(%{attrs | value: "vegan"})
               |> Repo.insert()

      assert %{user_id: ["has already been taken"]} = errors_on(changeset)
    end

    test "enforces foreign key constraint on user_id" do
      attrs = %{
        user_id: -1,
        category: "meals",
        key: "dietary_restriction",
        value: "vegetarian"
      }

      assert_raise Ecto.ConstraintError, fn ->
        %Preference{}
        |> Preference.changeset(attrs)
        |> Repo.insert!()
      end
    end

    test "preloads user association", %{user: user} do
      {:ok, preference} =
        %Preference{}
        |> Preference.changeset(%{
          user_id: user.id,
          category: "calendar",
          key: "default_view",
          value: "week"
        })
        |> Repo.insert()

      preference = Repo.preload(preference, :user)
      assert preference.user.id == user.id
    end

    test "different users can have the same category + key", %{user: user} do
      other_user = user_fixture()

      attrs = %{category: "meals", key: "dietary_restriction", value: "vegetarian"}

      assert {:ok, _} =
               %Preference{}
               |> Preference.changeset(Map.put(attrs, :user_id, user.id))
               |> Repo.insert()

      assert {:ok, _} =
               %Preference{}
               |> Preference.changeset(Map.put(attrs, :user_id, other_user.id))
               |> Repo.insert()
    end
  end
end
