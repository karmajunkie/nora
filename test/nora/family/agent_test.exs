defmodule Nora.Family.AgentTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Family.Agent, as: FamilyAgent

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "add_member/2" do
    test "adds a family member", %{user: user} do
      assert {:ok, member} =
               FamilyAgent.add_member(user.id, %{name: "Emma", relationship: "child"})

      assert member.name == "Emma"
      assert member.user_id == user.id
    end
  end

  describe "list_members/1" do
    test "lists members for a user", %{user: user} do
      {:ok, _} = FamilyAgent.add_member(user.id, %{name: "Emma", relationship: "child"})
      {:ok, _} = FamilyAgent.add_member(user.id, %{name: "Ben", relationship: "child"})

      assert {:ok, members} = FamilyAgent.list_members(user.id)
      assert length(members) == 2
    end
  end

  describe "list_all_members/0" do
    test "lists all members across users (shared data)", %{user: user} do
      other = user_fixture()
      {:ok, _} = FamilyAgent.add_member(user.id, %{name: "Emma", relationship: "child"})
      {:ok, _} = FamilyAgent.add_member(other.id, %{name: "Max", relationship: "child"})

      assert {:ok, members} = FamilyAgent.list_all_members()
      assert length(members) == 2
    end
  end

  describe "get_member/1" do
    test "gets a member by ID", %{user: user} do
      {:ok, member} = FamilyAgent.add_member(user.id, %{name: "Emma", relationship: "child"})

      assert {:ok, fetched} = FamilyAgent.get_member(member.id)
      assert fetched.id == member.id
    end

    test "returns error for missing member" do
      assert {:error, :not_found} = FamilyAgent.get_member(-1)
    end
  end

  describe "update_member/2" do
    test "updates a member", %{user: user} do
      {:ok, member} = FamilyAgent.add_member(user.id, %{name: "Emma", relationship: "child"})

      assert {:ok, updated} =
               FamilyAgent.update_member(member.id, %{school: "Lincoln Elementary"})

      assert updated.school == "Lincoln Elementary"
    end
  end

  describe "add_activity/2" do
    test "adds an activity to a member", %{user: user} do
      {:ok, member} = FamilyAgent.add_member(user.id, %{name: "Emma", relationship: "child"})

      attrs = %{
        name: "Soccer practice",
        day_of_week: "tuesday",
        start_time: ~T[16:00:00],
        end_time: ~T[17:30:00],
        location: "City Park"
      }

      assert {:ok, activity} = FamilyAgent.add_activity(member.id, attrs)
      assert activity.name == "Soccer practice"
      assert activity.member_id == member.id
    end
  end

  describe "list_activities/1" do
    test "lists activities for a member", %{user: user} do
      {:ok, member} = FamilyAgent.add_member(user.id, %{name: "Emma", relationship: "child"})

      {:ok, _} =
        FamilyAgent.add_activity(member.id, %{
          name: "Soccer",
          day_of_week: "tuesday",
          start_time: ~T[16:00:00],
          end_time: ~T[17:30:00]
        })

      assert {:ok, activities} = FamilyAgent.list_activities(member.id)
      assert length(activities) == 1
    end
  end

  describe "detect_conflicts/1" do
    test "detects overlapping commitments from different members", %{user: user} do
      {:ok, emma} = FamilyAgent.add_member(user.id, %{name: "Emma", relationship: "child"})
      {:ok, ben} = FamilyAgent.add_member(user.id, %{name: "Ben", relationship: "child"})

      {:ok, _} =
        FamilyAgent.add_activity(emma.id, %{
          name: "Soccer",
          day_of_week: "tuesday",
          start_time: ~T[16:00:00],
          end_time: ~T[17:30:00]
        })

      {:ok, _} =
        FamilyAgent.add_activity(ben.id, %{
          name: "Piano",
          day_of_week: "tuesday",
          start_time: ~T[16:30:00],
          end_time: ~T[17:30:00]
        })

      assert {:ok, conflicts} = FamilyAgent.detect_conflicts("tuesday")
      assert length(conflicts) == 1
    end
  end

  describe "parse_school_email/2" do
    test "parses permission slip email via LLM", %{user: user} do
      {:ok, _} =
        FamilyAgent.add_member(user.id, %{
          name: "Emma",
          relationship: "child",
          school: "Lincoln Elementary"
        })

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok,
         """
         TYPE: permission_slip
         DATE: 2026-03-15
         SUMMARY: Field trip permission slip for science museum
         """}
      end)

      message = %{
        from: "office@lincoln.edu",
        subject: "Permission Slip - Science Museum Trip",
        snippet: "Please sign and return the permission slip by March 15",
        tier: :"1",
        id: 1
      }

      assert {:ok, result} = FamilyAgent.parse_school_email(user, message)
      assert result.type == :permission_slip
      assert result.date == ~D[2026-03-15]
      assert result.summary =~ "science museum"
    end

    test "parses school closure email", %{user: user} do
      {:ok, _} =
        FamilyAgent.add_member(user.id, %{
          name: "Emma",
          relationship: "child",
          school: "Lincoln Elementary"
        })

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok,
         """
         TYPE: closure
         DATE: 2026-03-10
         SUMMARY: Snow day - school closed
         """}
      end)

      message = %{
        from: "admin@lincoln.edu",
        subject: "SNOW DAY - March 10",
        snippet: "Due to severe weather, Lincoln Elementary will be closed tomorrow",
        tier: :"1",
        id: 2
      }

      assert {:ok, result} = FamilyAgent.parse_school_email(user, message)
      assert result.type == :closure
      assert result.date == ~D[2026-03-10]
    end

    test "returns not_school_related when no school members exist", %{user: user} do
      {:ok, _} =
        FamilyAgent.add_member(user.id, %{name: "Partner", relationship: "spouse"})

      message = %{
        from: "admin@school.edu",
        subject: "School Notice",
        snippet: "Important update",
        tier: :"1",
        id: 3
      }

      assert {:ok, result} = FamilyAgent.parse_school_email(user, message)
      assert result.type == :not_school_related
    end
  end

  describe "PubSub email subscription" do
    test "handles triaged email events for school emails", %{user: user} do
      {:ok, _} =
        FamilyAgent.add_member(user.id, %{
          name: "Emma",
          relationship: "child",
          school: "Lincoln Elementary"
        })

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok,
         """
         TYPE: schedule_change
         DATE: none
         SUMMARY: Early dismissal at 1pm on Friday
         """}
      end)

      message = %{
        from: "office@lincoln.edu",
        subject: "Schedule Change",
        snippet: "Early dismissal this Friday",
        tier: :"2",
        id: 4
      }

      # Broadcast the event as the Email triage would
      Phoenix.PubSub.broadcast(Nora.PubSub, "email:triaged", {:email_triaged, user, message})

      # Synchronize to ensure the GenServer processed the message
      _ = :sys.get_state(FamilyAgent)
    end

    test "ignores Tier 3 emails", %{user: user} do
      message = %{
        from: "newsletter@school.edu",
        subject: "Weekly Newsletter",
        snippet: "This week in school...",
        tier: :"3",
        id: 5
      }

      # No LLM mock expectation — Tier 3 should be skipped
      Phoenix.PubSub.broadcast(Nora.PubSub, "email:triaged", {:email_triaged, user, message})

      # Synchronize
      _ = :sys.get_state(FamilyAgent)
    end
  end
end
