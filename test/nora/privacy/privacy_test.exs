defmodule Nora.PrivacyTest do
  use Nora.DataCase

  import Nora.AccountsFixtures

  alias Nora.Privacy
  alias Nora.Privacy.Rule

  setup do
    user = user_fixture()
    %{user: user}
  end

  describe "list_rules_for_user/1" do
    test "returns empty list when no custom rules exist", %{user: user} do
      assert Privacy.list_rules_for_user(user.id) == []
    end

    test "returns custom rules for a user", %{user: user} do
      %Rule{}
      |> Rule.changeset(%{user_id: user.id, data_type: "email", tier: "shared"})
      |> Repo.insert!()

      rules = Privacy.list_rules_for_user(user.id)
      assert length(rules) == 1
      assert hd(rules).data_type == "email"
      assert hd(rules).tier == :shared
    end

    test "does not return rules for other users", %{user: user} do
      other_user = user_fixture()

      %Rule{}
      |> Rule.changeset(%{user_id: other_user.id, data_type: "email", tier: "shared"})
      |> Repo.insert!()

      assert Privacy.list_rules_for_user(user.id) == []
    end
  end

  describe "upsert_rule/3" do
    test "creates a new rule", %{user: user} do
      assert {:ok, rule} = Privacy.upsert_rule(user.id, "email", :shared)
      assert rule.data_type == "email"
      assert rule.tier == :shared
    end

    test "updates an existing rule", %{user: user} do
      {:ok, _} = Privacy.upsert_rule(user.id, "email", :shared)
      {:ok, updated} = Privacy.upsert_rule(user.id, "email", :private)

      assert updated.tier == :private
      assert length(Privacy.list_rules_for_user(user.id)) == 1
    end
  end

  describe "delete_rule/2" do
    test "deletes an existing rule", %{user: user} do
      {:ok, _} = Privacy.upsert_rule(user.id, "email", :shared)
      assert :ok = Privacy.delete_rule(user.id, "email")
      assert Privacy.list_rules_for_user(user.id) == []
    end

    test "returns :ok when rule does not exist", %{user: user} do
      assert :ok = Privacy.delete_rule(user.id, "nonexistent")
    end
  end

  describe "get_rule/2" do
    test "returns a rule when it exists", %{user: user} do
      {:ok, _} = Privacy.upsert_rule(user.id, "email", :shared)
      assert %Rule{} = Privacy.get_rule(user.id, "email")
    end

    test "returns nil when no rule exists", %{user: user} do
      assert Privacy.get_rule(user.id, "email") == nil
    end
  end
end
