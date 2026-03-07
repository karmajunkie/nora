defmodule Nora.FamilyTest do
  use Nora.DataCase

  import Nora.AccountsFixtures

  alias Nora.Family

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "create_member/1" do
    test "creates a member with valid attributes", %{user: user} do
      attrs = %{
        user_id: user.id,
        name: "Emma",
        relationship: "child",
        school: "Lincoln Elementary",
        grade: "3rd"
      }

      assert {:ok, member} = Family.create_member(attrs)
      assert member.name == "Emma"
      assert member.relationship == "child"
      assert member.school == "Lincoln Elementary"
      assert member.grade == "3rd"
      assert member.privacy_tier == :shared
    end

    test "fails without required fields" do
      assert {:error, changeset} = Family.create_member(%{})
      assert %{name: ["can't be blank"], relationship: ["can't be blank"]} = errors_on(changeset)
    end

    test "fails with invalid relationship", %{user: user} do
      attrs = %{user_id: user.id, name: "Bob", relationship: "neighbor"}
      assert {:error, changeset} = Family.create_member(attrs)
      assert %{relationship: ["is invalid"]} = errors_on(changeset)
    end
  end

  describe "list_members/1" do
    test "returns members for a user", %{user: user} do
      {:ok, _} = Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})
      {:ok, _} = Family.create_member(%{user_id: user.id, name: "Ben", relationship: "child"})

      members = Family.list_members(user.id)
      assert length(members) == 2
      assert Enum.map(members, & &1.name) == ["Ben", "Emma"]
    end

    test "does not return other users' members", %{user: user} do
      other = user_fixture()
      {:ok, _} = Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})
      {:ok, _} = Family.create_member(%{user_id: other.id, name: "Max", relationship: "child"})

      members = Family.list_members(user.id)
      assert length(members) == 1
      assert hd(members).name == "Emma"
    end
  end

  describe "list_all_members/0" do
    test "returns members across all users", %{user: user} do
      other = user_fixture()
      {:ok, _} = Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})
      {:ok, _} = Family.create_member(%{user_id: other.id, name: "Max", relationship: "child"})

      members = Family.list_all_members()
      assert length(members) == 2
    end
  end

  describe "update_member/2" do
    test "updates a member", %{user: user} do
      {:ok, member} =
        Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})

      assert {:ok, updated} = Family.update_member(member, %{school: "Lincoln Elementary"})
      assert updated.school == "Lincoln Elementary"
    end
  end

  describe "delete_member/1" do
    test "deletes a member", %{user: user} do
      {:ok, member} =
        Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})

      assert {:ok, _} = Family.delete_member(member)
      assert Family.get_member(member.id) == nil
    end
  end

  describe "create_activity/1" do
    test "creates an activity with valid attributes", %{user: user} do
      {:ok, member} =
        Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})

      attrs = %{
        member_id: member.id,
        name: "Soccer practice",
        day_of_week: "tuesday",
        start_time: ~T[16:00:00],
        end_time: ~T[17:30:00],
        location: "City Park"
      }

      assert {:ok, activity} = Family.create_activity(attrs)
      assert activity.name == "Soccer practice"
      assert activity.day_of_week == "tuesday"
      assert activity.location == "City Park"
      assert activity.recurrence == "weekly"
    end

    test "fails with invalid day of week", %{user: user} do
      {:ok, member} =
        Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})

      attrs = %{
        member_id: member.id,
        name: "Soccer",
        day_of_week: "funday",
        start_time: ~T[16:00:00],
        end_time: ~T[17:30:00]
      }

      assert {:error, changeset} = Family.create_activity(attrs)
      assert %{day_of_week: ["is invalid"]} = errors_on(changeset)
    end

    test "fails when end_time is before start_time", %{user: user} do
      {:ok, member} =
        Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})

      attrs = %{
        member_id: member.id,
        name: "Soccer",
        day_of_week: "tuesday",
        start_time: ~T[17:30:00],
        end_time: ~T[16:00:00]
      }

      assert {:error, changeset} = Family.create_activity(attrs)
      assert %{end_time: ["must be after start time"]} = errors_on(changeset)
    end
  end

  describe "list_activities/1" do
    test "returns activities for a member", %{user: user} do
      {:ok, member} =
        Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})

      {:ok, _} =
        Family.create_activity(%{
          member_id: member.id,
          name: "Soccer",
          day_of_week: "tuesday",
          start_time: ~T[16:00:00],
          end_time: ~T[17:30:00]
        })

      {:ok, _} =
        Family.create_activity(%{
          member_id: member.id,
          name: "Piano",
          day_of_week: "thursday",
          start_time: ~T[15:00:00],
          end_time: ~T[16:00:00]
        })

      activities = Family.list_activities(member.id)
      assert length(activities) == 2
    end
  end

  describe "detect_conflicts/1" do
    test "detects overlapping activities from different members", %{user: user} do
      {:ok, emma} = Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})
      {:ok, ben} = Family.create_member(%{user_id: user.id, name: "Ben", relationship: "child"})

      {:ok, _} =
        Family.create_activity(%{
          member_id: emma.id,
          name: "Soccer",
          day_of_week: "tuesday",
          start_time: ~T[16:00:00],
          end_time: ~T[17:30:00]
        })

      {:ok, _} =
        Family.create_activity(%{
          member_id: ben.id,
          name: "Piano",
          day_of_week: "tuesday",
          start_time: ~T[16:30:00],
          end_time: ~T[17:30:00]
        })

      conflicts = Family.detect_conflicts("tuesday")
      assert length(conflicts) == 1

      [conflict_group] = conflicts
      assert length(conflict_group) == 2
      names = Enum.map(conflict_group, & &1.name)
      assert "Soccer" in names
      assert "Piano" in names
    end

    test "does not flag activities from the same member as conflicts", %{user: user} do
      {:ok, emma} = Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})

      {:ok, _} =
        Family.create_activity(%{
          member_id: emma.id,
          name: "Soccer",
          day_of_week: "tuesday",
          start_time: ~T[16:00:00],
          end_time: ~T[17:30:00]
        })

      {:ok, _} =
        Family.create_activity(%{
          member_id: emma.id,
          name: "Piano",
          day_of_week: "tuesday",
          start_time: ~T[16:30:00],
          end_time: ~T[17:30:00]
        })

      conflicts = Family.detect_conflicts("tuesday")
      assert conflicts == []
    end

    test "returns empty when no conflicts exist", %{user: user} do
      {:ok, emma} = Family.create_member(%{user_id: user.id, name: "Emma", relationship: "child"})
      {:ok, ben} = Family.create_member(%{user_id: user.id, name: "Ben", relationship: "child"})

      {:ok, _} =
        Family.create_activity(%{
          member_id: emma.id,
          name: "Soccer",
          day_of_week: "tuesday",
          start_time: ~T[16:00:00],
          end_time: ~T[17:00:00]
        })

      {:ok, _} =
        Family.create_activity(%{
          member_id: ben.id,
          name: "Piano",
          day_of_week: "tuesday",
          start_time: ~T[17:00:00],
          end_time: ~T[18:00:00]
        })

      # Activities are adjacent (no overlap) — not a conflict
      conflicts = Family.detect_conflicts("tuesday")
      assert conflicts == []
    end
  end

  describe "members_at_school/1" do
    test "finds members at a school", %{user: user} do
      {:ok, _} =
        Family.create_member(%{
          user_id: user.id,
          name: "Emma",
          relationship: "child",
          school: "Lincoln Elementary"
        })

      {:ok, _} =
        Family.create_member(%{
          user_id: user.id,
          name: "Ben",
          relationship: "child",
          school: "Jefferson Middle"
        })

      members = Family.members_at_school("Lincoln")
      assert length(members) == 1
      assert hd(members).name == "Emma"
    end
  end
end
