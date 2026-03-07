defmodule Nora.RoutinesTest do
  use Nora.DataCase

  import Nora.AccountsFixtures

  alias Nora.Routines
  alias Nora.Routines.Habit
  alias Nora.Routines.HabitEntry
  alias Nora.Routines.Routine

  # ── Routines CRUD ──────────────────────────────────────

  describe "create_routine/1" do
    test "creates a routine with valid attrs" do
      attrs = %{
        name: "Morning Routine",
        schedule: "0 7 * * 1-5",
        checklist_items: Jason.encode!(["Pack lunches", "Check backpacks"]),
        assigned_user_ids: Jason.encode!([1, 2])
      }

      assert {:ok, %Routine{} = routine} = Routines.create_routine(attrs)
      assert routine.name == "Morning Routine"
      assert routine.schedule == "0 7 * * 1-5"
      assert routine.active == true
      assert Routine.decode_checklist_items(routine) == ["Pack lunches", "Check backpacks"]
      assert Routine.decode_assigned_user_ids(routine) == [1, 2]
    end

    test "returns error with missing name" do
      assert {:error, changeset} = Routines.create_routine(%{schedule: "0 7 * * *"})
      assert %{name: ["can't be blank"]} = errors_on(changeset)
    end
  end

  describe "list_routines/0" do
    test "returns all routines" do
      {:ok, _} = Routines.create_routine(%{name: "Morning", schedule: "0 7 * * *"})
      {:ok, _} = Routines.create_routine(%{name: "Evening", schedule: "0 20 * * *"})

      routines = Routines.list_routines()
      assert length(routines) == 2
    end
  end

  describe "list_active_routines/0" do
    test "returns only active routines" do
      {:ok, _} = Routines.create_routine(%{name: "Active", schedule: "0 7 * * *", active: true})

      {:ok, _} =
        Routines.create_routine(%{name: "Inactive", schedule: "0 7 * * *", active: false})

      routines = Routines.list_active_routines()
      assert length(routines) == 1
      assert hd(routines).name == "Active"
    end
  end

  describe "get_routine/1" do
    test "returns routine by ID" do
      {:ok, routine} = Routines.create_routine(%{name: "Test", schedule: "0 7 * * *"})
      assert Routines.get_routine(routine.id).id == routine.id
    end

    test "returns nil for non-existent ID" do
      assert Routines.get_routine(999) == nil
    end
  end

  describe "update_routine/2" do
    test "updates a routine" do
      {:ok, routine} = Routines.create_routine(%{name: "Test", schedule: "0 7 * * *"})
      assert {:ok, updated} = Routines.update_routine(routine, %{name: "Updated"})
      assert updated.name == "Updated"
    end
  end

  describe "delete_routine/1" do
    test "deletes a routine" do
      {:ok, routine} = Routines.create_routine(%{name: "Test", schedule: "0 7 * * *"})
      assert {:ok, _} = Routines.delete_routine(routine)
      assert Routines.get_routine(routine.id) == nil
    end
  end

  # ── Habits CRUD ────────────────────────────────────────

  describe "create_habit/1" do
    test "creates a habit with valid attrs", %{} do
      user = user_fixture()

      attrs = %{
        user_id: user.id,
        name: "Daily walk",
        goal_frequency: "5x/week"
      }

      assert {:ok, %Habit{} = habit} = Routines.create_habit(attrs)
      assert habit.name == "Daily walk"
      assert habit.goal_frequency == "5x/week"
      assert habit.current_streak == 0
      assert habit.best_streak == 0
      assert habit.active == true
      assert habit.backoff_count == 0
      assert habit.privacy_tier == :private
    end

    test "returns error with missing name" do
      user = user_fixture()

      assert {:error, changeset} =
               Routines.create_habit(%{user_id: user.id, goal_frequency: "3x/week"})

      assert %{name: ["can't be blank"]} = errors_on(changeset)
    end
  end

  describe "list_habits_for_user/1" do
    test "returns only habits for the given user" do
      user1 = user_fixture()
      user2 = user_fixture()

      {:ok, _} =
        Routines.create_habit(%{user_id: user1.id, name: "Walk", goal_frequency: "5x/week"})

      {:ok, _} =
        Routines.create_habit(%{user_id: user2.id, name: "Read", goal_frequency: "daily"})

      habits = Routines.list_habits_for_user(user1.id)
      assert length(habits) == 1
      assert hd(habits).name == "Walk"
    end
  end

  describe "list_active_habits_for_user/1" do
    test "returns only active habits for the user" do
      user = user_fixture()

      {:ok, _} =
        Routines.create_habit(%{user_id: user.id, name: "Walk", goal_frequency: "5x/week"})

      {:ok, _} =
        Routines.create_habit(%{
          user_id: user.id,
          name: "Meditate",
          goal_frequency: "daily",
          active: false
        })

      habits = Routines.list_active_habits_for_user(user.id)
      assert length(habits) == 1
      assert hd(habits).name == "Walk"
    end
  end

  describe "get_habit/1" do
    test "returns habit by ID" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{user_id: user.id, name: "Walk", goal_frequency: "daily"})

      assert Routines.get_habit(habit.id).id == habit.id
    end
  end

  describe "update_habit/2" do
    test "updates a habit" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{user_id: user.id, name: "Walk", goal_frequency: "daily"})

      assert {:ok, updated} = Routines.update_habit(habit, %{name: "Jog"})
      assert updated.name == "Jog"
    end
  end

  describe "pause_habit/1" do
    test "sets habit to inactive" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{user_id: user.id, name: "Walk", goal_frequency: "daily"})

      assert {:ok, paused} = Routines.pause_habit(habit)
      assert paused.active == false
    end
  end

  describe "resume_habit/1" do
    test "sets habit to active and resets backoff" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{
          user_id: user.id,
          name: "Walk",
          goal_frequency: "daily",
          active: false,
          backoff_count: 5
        })

      assert {:ok, resumed} = Routines.resume_habit(habit)
      assert resumed.active == true
      assert resumed.backoff_count == 0
    end
  end

  # ── Habit Entries ──────────────────────────────────────

  describe "record_habit_entry/2" do
    test "records a completed entry" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{user_id: user.id, name: "Walk", goal_frequency: "daily"})

      today = Date.utc_today()

      assert {:ok, %HabitEntry{} = entry} =
               Routines.record_habit_entry(habit, %{date: today, completed: true})

      assert entry.habit_id == habit.id
      assert entry.date == today
      assert entry.completed == true
    end

    test "prevents duplicate entries for same habit+date" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{user_id: user.id, name: "Walk", goal_frequency: "daily"})

      today = Date.utc_today()

      assert {:ok, _} = Routines.record_habit_entry(habit, %{date: today, completed: true})

      assert {:error, changeset} =
               Routines.record_habit_entry(habit, %{date: today, completed: false})

      assert %{habit_id: _} = errors_on(changeset)
    end
  end

  describe "entries_for_habit/1" do
    test "returns entries for a habit ordered by date desc" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{user_id: user.id, name: "Walk", goal_frequency: "daily"})

      today = Date.utc_today()

      {:ok, _} = Routines.record_habit_entry(habit, %{date: Date.add(today, -2), completed: true})

      {:ok, _} =
        Routines.record_habit_entry(habit, %{date: Date.add(today, -1), completed: false})

      {:ok, _} = Routines.record_habit_entry(habit, %{date: today, completed: true})

      entries = Routines.entries_for_habit(habit.id)
      assert length(entries) == 3
      assert hd(entries).date == today
    end
  end

  # ── Streak Calculation ─────────────────────────────────

  describe "calculate_streak/1" do
    test "calculates consecutive completed days" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{user_id: user.id, name: "Walk", goal_frequency: "daily"})

      today = Date.utc_today()

      {:ok, _} = Routines.record_habit_entry(habit, %{date: Date.add(today, -2), completed: true})
      {:ok, _} = Routines.record_habit_entry(habit, %{date: Date.add(today, -1), completed: true})
      {:ok, _} = Routines.record_habit_entry(habit, %{date: today, completed: true})

      assert Routines.calculate_streak(habit.id) == 3
    end

    test "streak breaks on missed day" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{user_id: user.id, name: "Walk", goal_frequency: "daily"})

      today = Date.utc_today()

      {:ok, _} = Routines.record_habit_entry(habit, %{date: Date.add(today, -3), completed: true})
      # gap on -2
      {:ok, _} = Routines.record_habit_entry(habit, %{date: Date.add(today, -1), completed: true})
      {:ok, _} = Routines.record_habit_entry(habit, %{date: today, completed: true})

      assert Routines.calculate_streak(habit.id) == 2
    end

    test "streak breaks on incomplete entry" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{user_id: user.id, name: "Walk", goal_frequency: "daily"})

      today = Date.utc_today()

      {:ok, _} = Routines.record_habit_entry(habit, %{date: Date.add(today, -2), completed: true})

      {:ok, _} =
        Routines.record_habit_entry(habit, %{date: Date.add(today, -1), completed: false})

      {:ok, _} = Routines.record_habit_entry(habit, %{date: today, completed: true})

      assert Routines.calculate_streak(habit.id) == 1
    end

    test "returns 0 for no entries" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{user_id: user.id, name: "Walk", goal_frequency: "daily"})

      assert Routines.calculate_streak(habit.id) == 0
    end
  end

  # ── Update Streaks ─────────────────────────────────────

  describe "update_streaks/1" do
    test "updates current_streak and best_streak" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{user_id: user.id, name: "Walk", goal_frequency: "daily"})

      today = Date.utc_today()

      {:ok, _} = Routines.record_habit_entry(habit, %{date: Date.add(today, -1), completed: true})
      {:ok, _} = Routines.record_habit_entry(habit, %{date: today, completed: true})

      assert {:ok, updated} = Routines.update_streaks(habit)
      assert updated.current_streak == 2
      assert updated.best_streak == 2
    end

    test "preserves best_streak when current drops" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{
          user_id: user.id,
          name: "Walk",
          goal_frequency: "daily",
          best_streak: 5
        })

      assert {:ok, updated} = Routines.update_streaks(habit)
      assert updated.current_streak == 0
      assert updated.best_streak == 5
    end
  end

  # ── Backoff Logic ──────────────────────────────────────

  describe "increment_backoff/1" do
    test "increments backoff_count" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{user_id: user.id, name: "Walk", goal_frequency: "daily"})

      assert {:ok, updated} = Routines.increment_backoff(habit)
      assert updated.backoff_count == 1
    end
  end

  describe "reset_backoff/1" do
    test "resets backoff_count to 0" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{
          user_id: user.id,
          name: "Walk",
          goal_frequency: "daily",
          backoff_count: 3
        })

      assert {:ok, updated} = Routines.reset_backoff(habit)
      assert updated.backoff_count == 0
    end
  end

  describe "should_backoff?/1" do
    test "returns true when backoff_count >= 5" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{
          user_id: user.id,
          name: "Walk",
          goal_frequency: "daily",
          backoff_count: 5
        })

      assert Routines.should_backoff?(habit)
    end

    test "returns false when backoff_count < 5" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{
          user_id: user.id,
          name: "Walk",
          goal_frequency: "daily",
          backoff_count: 4
        })

      refute Routines.should_backoff?(habit)
    end
  end

  # ── Weekly Completion Rate ─────────────────────────────

  describe "weekly_completion_rate/2" do
    test "calculates completion rate over N weeks" do
      user = user_fixture()

      {:ok, habit} =
        Routines.create_habit(%{user_id: user.id, name: "Walk", goal_frequency: "3x/week"})

      today = Date.utc_today()

      # Complete 5 of last 7 days
      for offset <- -6..0 do
        completed = offset > -3

        {:ok, _} =
          Routines.record_habit_entry(habit, %{
            date: Date.add(today, offset),
            completed: completed
          })
      end

      rate = Routines.weekly_completion_rate(habit.id, 1)

      # offset > -3 means {-2, -1, 0} = 3 completed, 4 not
      # Rate = 3/7
      assert_in_delta rate, 3 / 7, 0.01
    end
  end

  # ── Parse Goal Frequency ───────────────────────────────

  describe "parse_goal_frequency/1" do
    test "parses Nx/week format" do
      assert Routines.parse_goal_frequency("3x/week") == {:ok, 3, :week}
    end

    test "parses daily format" do
      assert Routines.parse_goal_frequency("daily") == {:ok, 7, :week}
    end

    test "parses Nx/month format" do
      assert Routines.parse_goal_frequency("10x/month") == {:ok, 10, :month}
    end

    test "returns error for unrecognized format" do
      assert Routines.parse_goal_frequency("sometimes") == :error
    end
  end
end
