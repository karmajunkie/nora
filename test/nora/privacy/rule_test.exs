defmodule Nora.Privacy.RuleTest do
  use Nora.DataCase

  import Nora.AccountsFixtures

  alias Nora.Privacy.Rule

  describe "changeset/2" do
    test "valid changeset with required fields" do
      user = user_fixture()

      changeset =
        Rule.changeset(%Rule{}, %{
          user_id: user.id,
          data_type: "email",
          tier: "private"
        })

      assert changeset.valid?
    end

    test "requires user_id" do
      changeset = Rule.changeset(%Rule{}, %{data_type: "email", tier: "private"})
      assert %{user_id: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires data_type" do
      user = user_fixture()
      changeset = Rule.changeset(%Rule{}, %{user_id: user.id, tier: "private"})
      assert %{data_type: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires tier" do
      user = user_fixture()
      changeset = Rule.changeset(%Rule{}, %{user_id: user.id, data_type: "email"})
      assert %{tier: ["can't be blank"]} = errors_on(changeset)
    end

    test "validates tier is one of shared, private, strategic" do
      user = user_fixture()

      changeset =
        Rule.changeset(%Rule{}, %{
          user_id: user.id,
          data_type: "email",
          tier: "invalid"
        })

      assert %{tier: ["is invalid"]} = errors_on(changeset)
    end

    test "valid tiers are accepted" do
      user = user_fixture()

      for tier <- ["shared", "private", "strategic"] do
        changeset =
          Rule.changeset(%Rule{}, %{
            user_id: user.id,
            data_type: "email",
            tier: tier
          })

        assert changeset.valid?, "Expected tier #{tier} to be valid"
      end
    end
  end

  describe "database constraints" do
    test "unique constraint on user_id + data_type" do
      user = user_fixture()

      {:ok, _rule} =
        %Rule{}
        |> Rule.changeset(%{user_id: user.id, data_type: "email", tier: "private"})
        |> Repo.insert()

      assert {:error, changeset} =
               %Rule{}
               |> Rule.changeset(%{user_id: user.id, data_type: "email", tier: "shared"})
               |> Repo.insert()

      # SQLite puts constraint error on first field in composite index (user_id)
      errors = errors_on(changeset)
      assert errors[:user_id] || errors[:data_type]
    end
  end
end
