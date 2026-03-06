defmodule Nora.Privacy.EngineTest do
  use Nora.DataCase

  import Nora.AccountsFixtures

  alias Nora.Privacy.Engine
  alias Nora.Privacy.Rule

  setup do
    owner = user_fixture()
    other_user = user_fixture()
    %{owner: owner, other_user: other_user}
  end

  describe "default_rules/0" do
    test "returns a map of data types to default tiers" do
      rules = Engine.default_rules()

      assert is_map(rules)
      assert rules.calendar == :strategic
      assert rules.email == :private
      assert rules.bills == :shared
      assert rules.meals == :shared
      assert rules.tasks_personal == :private
      assert rules.tasks_work == :private
      assert rules.health == :private
      assert rules.family == :shared
      assert rules.social == :shared
      assert rules.routines == :private
    end
  end

  describe "classify/1" do
    test "classifies a data item using default rules" do
      assert Engine.classify(%{type: :email, content: "some email"}) == :private
      assert Engine.classify(%{type: :calendar, content: "meeting"}) == :strategic
      assert Engine.classify(%{type: :bills, content: "electric bill"}) == :shared
      assert Engine.classify(%{type: :health, content: "doctor visit"}) == :private
    end

    test "classifies unknown data types as private by default" do
      assert Engine.classify(%{type: :unknown_thing, content: "stuff"}) == :private
    end
  end

  describe "check_access/3" do
    test "shared data is allowed for all users", %{owner: owner, other_user: other_user} do
      data_item = %{type: :bills, content: "Electric bill $150", owner_id: owner.id}

      assert Engine.check_access(other_user.id, data_item, owner.id) == :allowed
      assert Engine.check_access(owner.id, data_item, owner.id) == :allowed
    end

    test "private data is allowed for owner", %{owner: owner} do
      data_item = %{type: :email, content: "Personal email", owner_id: owner.id}

      assert Engine.check_access(owner.id, data_item, owner.id) == :allowed
    end

    test "private data is denied to non-owner", %{owner: owner, other_user: other_user} do
      data_item = %{type: :email, content: "Personal email", owner_id: owner.id}

      assert Engine.check_access(other_user.id, data_item, owner.id) == :denied
    end

    test "strategic data is allowed for owner", %{owner: owner} do
      data_item = %{type: :calendar, content: "Doctor at 3pm", owner_id: owner.id}

      assert Engine.check_access(owner.id, data_item, owner.id) == :allowed
    end

    test "strategic data is redacted for non-owner", %{owner: owner, other_user: other_user} do
      data_item = %{type: :calendar, content: "Doctor at 3pm", owner_id: owner.id}

      assert Engine.check_access(other_user.id, data_item, owner.id) == :redacted
    end

    test "custom rules override defaults", %{owner: owner, other_user: other_user} do
      # Owner sets calendar to shared instead of strategic
      %Rule{}
      |> Rule.changeset(%{user_id: owner.id, data_type: "calendar", tier: "shared"})
      |> Repo.insert!()

      data_item = %{type: :calendar, content: "Doctor at 3pm", owner_id: owner.id}

      # Now other user should get :allowed instead of :redacted
      assert Engine.check_access(other_user.id, data_item, owner.id) == :allowed
    end

    test "bills detected in email are classified as shared", %{
      owner: owner,
      other_user: other_user
    } do
      data_item = %{type: :bills, content: "Electric bill $150 due Mar 15", owner_id: owner.id}

      assert Engine.check_access(other_user.id, data_item, owner.id) == :allowed
    end
  end

  describe "redact/2" do
    test "redacts health appointment to generic appointment" do
      data = %{type: :health, title: "Cardiology checkup", time: "3:00 PM"}
      redacted = Engine.redact(data, :health)

      assert redacted.title == "appointment"
      assert redacted.time == "3:00 PM"
    end

    test "redacts work calendar event to busy" do
      data = %{type: :calendar, title: "Q4 Strategy Review", time: "2:00 PM"}
      redacted = Engine.redact(data, :calendar)

      assert redacted.title == "busy"
      assert redacted.time == "2:00 PM"
    end

    test "redacts email to minimal info" do
      data = %{type: :email, subject: "Your test results", from: "doctor@clinic.com"}
      redacted = Engine.redact(data, :email)

      assert redacted.subject == "private message"
      refute Map.has_key?(redacted, :from)
    end

    test "generic redaction for unknown types" do
      data = %{type: :something, title: "Secret stuff", detail: "hidden"}
      redacted = Engine.redact(data, :something)

      assert redacted.title == "private"
      refute Map.has_key?(redacted, :detail)
    end
  end

  describe "get_effective_tier/2" do
    test "returns default tier when no custom rule exists", %{owner: owner} do
      assert Engine.get_effective_tier(owner.id, :email) == :private
      assert Engine.get_effective_tier(owner.id, :bills) == :shared
    end

    test "returns custom tier when user has override", %{owner: owner} do
      %Rule{}
      |> Rule.changeset(%{user_id: owner.id, data_type: "calendar", tier: "shared"})
      |> Repo.insert!()

      assert Engine.get_effective_tier(owner.id, :calendar) == :shared
    end
  end
end
