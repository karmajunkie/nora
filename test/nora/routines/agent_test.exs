defmodule Nora.Routines.AgentTest do
  use Nora.DataCase

  import Nora.AccountsFixtures

  alias Nora.Routines
  alias Nora.Routines.Agent, as: RoutinesAgent

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  # ── Routines ───────────────────────────────────────────

  describe "create_routine/1" do
    test "creates a routine via agent" do
      attrs = %{
        name: "Morning Routine",
        schedule: "0 7 * * 1-5",
        checklist_items: Jason.encode!(["Pack lunches", "Backpacks"])
      }

      assert {:ok, routine} = RoutinesAgent.create_routine(attrs)
      assert routine.name == "Morning Routine"
    end
  end

  describe "list_routines/0" do
    test "lists all routines" do
      {:ok, _} = RoutinesAgent.create_routine(%{name: "A", schedule: "0 7 * * *"})
      {:ok, _} = RoutinesAgent.create_routine(%{name: "B", schedule: "0 20 * * *"})

      assert {:ok, routines} = RoutinesAgent.list_routines()
      assert length(routines) == 2
    end
  end

  describe "get_routine/1" do
    test "returns routine by ID" do
      {:ok, routine} = RoutinesAgent.create_routine(%{name: "Test", schedule: "0 7 * * *"})
      assert {:ok, found} = RoutinesAgent.get_routine(routine.id)
      assert found.id == routine.id
    end

    test "returns error for missing routine" do
      assert {:error, :not_found} = RoutinesAgent.get_routine(999)
    end
  end

  describe "update_routine/2" do
    test "updates a routine" do
      {:ok, routine} = RoutinesAgent.create_routine(%{name: "Test", schedule: "0 7 * * *"})
      assert {:ok, updated} = RoutinesAgent.update_routine(routine.id, %{name: "Updated"})
      assert updated.name == "Updated"
    end
  end

  describe "delete_routine/1" do
    test "deletes a routine" do
      {:ok, routine} = RoutinesAgent.create_routine(%{name: "Test", schedule: "0 7 * * *"})
      assert {:ok, _} = RoutinesAgent.delete_routine(routine.id)
      assert {:error, :not_found} = RoutinesAgent.get_routine(routine.id)
    end
  end

  # ── Habits ─────────────────────────────────────────────

  describe "create_habit/2" do
    test "creates a habit for a user", %{user: user} do
      attrs = %{name: "Walk", goal_frequency: "5x/week"}

      assert {:ok, habit} = RoutinesAgent.create_habit(user.id, attrs)
      assert habit.name == "Walk"
      assert habit.user_id == user.id
      assert habit.privacy_tier == :private
    end
  end

  describe "list_habits/1" do
    test "lists habits for a user", %{user: user} do
      {:ok, _} = RoutinesAgent.create_habit(user.id, %{name: "Walk", goal_frequency: "daily"})
      {:ok, _} = RoutinesAgent.create_habit(user.id, %{name: "Read", goal_frequency: "daily"})

      assert {:ok, habits} = RoutinesAgent.list_habits(user.id)
      assert length(habits) == 2
    end
  end

  describe "get_habit/1" do
    test "returns habit by ID", %{user: user} do
      {:ok, habit} = RoutinesAgent.create_habit(user.id, %{name: "Walk", goal_frequency: "daily"})
      assert {:ok, found} = RoutinesAgent.get_habit(habit.id)
      assert found.id == habit.id
    end

    test "returns error for missing habit" do
      assert {:error, :not_found} = RoutinesAgent.get_habit(999)
    end
  end

  describe "record_check_in/3" do
    test "records a completed check-in and resets backoff", %{user: user} do
      {:ok, habit} = RoutinesAgent.create_habit(user.id, %{name: "Walk", goal_frequency: "daily"})

      assert {:ok, entry} = RoutinesAgent.record_check_in(habit.id, true)
      assert entry.completed == true

      # Streaks should be updated
      {:ok, updated} = RoutinesAgent.get_habit(habit.id)
      assert updated.current_streak == 1
    end

    test "records a skipped check-in", %{user: user} do
      {:ok, habit} = RoutinesAgent.create_habit(user.id, %{name: "Walk", goal_frequency: "daily"})

      assert {:ok, entry} = RoutinesAgent.record_check_in(habit.id, false)
      assert entry.completed == false
    end
  end

  describe "pause_habit/1" do
    test "pauses a habit", %{user: user} do
      {:ok, habit} = RoutinesAgent.create_habit(user.id, %{name: "Walk", goal_frequency: "daily"})
      assert {:ok, paused} = RoutinesAgent.pause_habit(habit.id)
      assert paused.active == false
    end
  end

  describe "resume_habit/1" do
    test "resumes a habit and resets backoff", %{user: user} do
      {:ok, habit} =
        Routines.create_habit(%{
          user_id: user.id,
          name: "Walk",
          goal_frequency: "daily",
          active: false,
          backoff_count: 5
        })

      assert {:ok, resumed} = RoutinesAgent.resume_habit(habit.id)
      assert resumed.active == true
      assert resumed.backoff_count == 0
    end
  end

  describe "habit_summary/2" do
    test "returns summary for a habit", %{user: user} do
      {:ok, habit} =
        RoutinesAgent.create_habit(user.id, %{name: "Walk", goal_frequency: "3x/week"})

      today = Date.utc_today()

      {:ok, _} = Routines.record_habit_entry(habit, %{date: Date.add(today, -1), completed: true})
      {:ok, _} = Routines.record_habit_entry(habit, %{date: today, completed: true})

      assert {:ok, summary} = RoutinesAgent.habit_summary(habit.id)
      assert summary.name == "Walk"
      assert summary.current_streak == 2
      assert is_float(summary.weekly_rate)
    end
  end
end
