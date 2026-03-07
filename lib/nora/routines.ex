defmodule Nora.Routines do
  @moduledoc """
  Context module for routines and habits.

  Provides CRUD operations and query helpers for family routines,
  personal habits, and habit entries. Habits are private (per-user)
  while routines are shared household data.
  """

  import Ecto.Query

  alias Nora.Repo
  alias Nora.Routines.Habit
  alias Nora.Routines.HabitEntry
  alias Nora.Routines.Routine

  # ── Routines CRUD ──────────────────────────────────────

  @doc """
  Create a new routine.
  """
  @spec create_routine(map()) :: {:ok, Routine.t()} | {:error, Ecto.Changeset.t()}
  def create_routine(attrs) do
    %Routine{}
    |> Routine.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  List all routines.
  """
  @spec list_routines() :: [Routine.t()]
  def list_routines do
    Repo.all(Routine)
  end

  @doc """
  List all active routines.
  """
  @spec list_active_routines() :: [Routine.t()]
  def list_active_routines do
    Routine
    |> where([r], r.active == true)
    |> Repo.all()
  end

  @doc """
  Get a routine by ID. Returns nil if not found.
  """
  @spec get_routine(integer()) :: Routine.t() | nil
  def get_routine(id) do
    Repo.get(Routine, id)
  end

  @doc """
  Update an existing routine.
  """
  @spec update_routine(Routine.t(), map()) :: {:ok, Routine.t()} | {:error, Ecto.Changeset.t()}
  def update_routine(%Routine{} = routine, attrs) do
    routine
    |> Routine.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Delete a routine.
  """
  @spec delete_routine(Routine.t()) :: {:ok, Routine.t()} | {:error, Ecto.Changeset.t()}
  def delete_routine(%Routine{} = routine) do
    Repo.delete(routine)
  end

  # ── Habits CRUD ────────────────────────────────────────

  @doc """
  Create a new habit. The `user_id` must be set in attrs.
  """
  @spec create_habit(map()) :: {:ok, Habit.t()} | {:error, Ecto.Changeset.t()}
  def create_habit(attrs) do
    %Habit{}
    |> Habit.changeset(Map.drop(attrs, [:user_id]))
    |> Ecto.Changeset.put_change(:user_id, attrs[:user_id] || attrs["user_id"])
    |> Repo.insert()
  end

  @doc """
  List all habits for a user.
  """
  @spec list_habits_for_user(integer()) :: [Habit.t()]
  def list_habits_for_user(user_id) do
    Habit
    |> where([h], h.user_id == ^user_id)
    |> Repo.all()
  end

  @doc """
  List active habits for a user.
  """
  @spec list_active_habits_for_user(integer()) :: [Habit.t()]
  def list_active_habits_for_user(user_id) do
    Habit
    |> where([h], h.user_id == ^user_id and h.active == true)
    |> Repo.all()
  end

  @doc """
  Get a habit by ID. Returns nil if not found.
  """
  @spec get_habit(integer()) :: Habit.t() | nil
  def get_habit(id) do
    Repo.get(Habit, id)
  end

  @doc """
  Get a habit by ID, preloading entries.
  """
  @spec get_habit_with_entries(integer()) :: Habit.t() | nil
  def get_habit_with_entries(id) do
    Habit
    |> Repo.get(id)
    |> Repo.preload(:entries)
  end

  @doc """
  Update an existing habit.
  """
  @spec update_habit(Habit.t(), map()) :: {:ok, Habit.t()} | {:error, Ecto.Changeset.t()}
  def update_habit(%Habit{} = habit, attrs) do
    habit
    |> Habit.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Pause a habit (set active to false).
  """
  @spec pause_habit(Habit.t()) :: {:ok, Habit.t()} | {:error, Ecto.Changeset.t()}
  def pause_habit(%Habit{} = habit) do
    update_habit(habit, %{active: false})
  end

  @doc """
  Resume a habit (set active to true, reset backoff count).
  """
  @spec resume_habit(Habit.t()) :: {:ok, Habit.t()} | {:error, Ecto.Changeset.t()}
  def resume_habit(%Habit{} = habit) do
    update_habit(habit, %{active: true, backoff_count: 0})
  end

  # ── Habit Entries ──────────────────────────────────────

  @doc """
  Record a habit entry for a given habit.
  """
  @spec record_habit_entry(Habit.t(), map()) ::
          {:ok, HabitEntry.t()} | {:error, Ecto.Changeset.t()}
  def record_habit_entry(%Habit{} = habit, attrs) do
    %HabitEntry{habit_id: habit.id}
    |> HabitEntry.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  List entries for a habit, ordered by date descending.
  """
  @spec entries_for_habit(integer()) :: [HabitEntry.t()]
  def entries_for_habit(habit_id) do
    HabitEntry
    |> where([e], e.habit_id == ^habit_id)
    |> order_by([e], desc: e.date)
    |> Repo.all()
  end

  # ── Streak Calculation ─────────────────────────────────

  @doc """
  Calculate the current streak (consecutive completed days ending at today).
  """
  @spec calculate_streak(integer()) :: non_neg_integer()
  def calculate_streak(habit_id) do
    today = Date.utc_today()

    completed_dates =
      HabitEntry
      |> where([e], e.habit_id == ^habit_id and e.completed == true)
      |> select([e], e.date)
      |> Repo.all()
      |> MapSet.new()

    count_consecutive_days(today, completed_dates, 0)
  end

  defp count_consecutive_days(date, completed_dates, count) do
    if MapSet.member?(completed_dates, date) do
      count_consecutive_days(Date.add(date, -1), completed_dates, count + 1)
    else
      count
    end
  end

  @doc """
  Update streak fields on a habit based on current entries.
  """
  @spec update_streaks(Habit.t()) :: {:ok, Habit.t()} | {:error, Ecto.Changeset.t()}
  def update_streaks(%Habit{} = habit) do
    current = calculate_streak(habit.id)
    best = max(current, habit.best_streak)

    update_habit(habit, %{current_streak: current, best_streak: best})
  end

  # ── Backoff Logic ──────────────────────────────────────

  @backoff_threshold 5

  @doc """
  Increment the backoff count for a habit (when a check-in is ignored).
  """
  @spec increment_backoff(Habit.t()) :: {:ok, Habit.t()} | {:error, Ecto.Changeset.t()}
  def increment_backoff(%Habit{} = habit) do
    update_habit(habit, %{backoff_count: habit.backoff_count + 1})
  end

  @doc """
  Reset the backoff count to 0 (when user responds to a check-in).
  """
  @spec reset_backoff(Habit.t()) :: {:ok, Habit.t()} | {:error, Ecto.Changeset.t()}
  def reset_backoff(%Habit{} = habit) do
    update_habit(habit, %{backoff_count: 0})
  end

  @doc """
  Check if a habit should trigger a backoff message (5+ consecutive ignores).
  """
  @spec should_backoff?(Habit.t()) :: boolean()
  def should_backoff?(%Habit{backoff_count: count}) do
    count >= @backoff_threshold
  end

  # ── Weekly Completion Rate ─────────────────────────────

  @doc """
  Calculate the completion rate over the last N weeks.

  Returns a float between 0.0 and 1.0.
  """
  @spec weekly_completion_rate(integer(), pos_integer()) :: float()
  def weekly_completion_rate(habit_id, weeks) do
    today = Date.utc_today()
    start_date = Date.add(today, -(weeks * 7) + 1)

    entries =
      HabitEntry
      |> where([e], e.habit_id == ^habit_id and e.date >= ^start_date and e.date <= ^today)
      |> Repo.all()

    total_days = Date.diff(today, start_date) + 1
    completed = Enum.count(entries, & &1.completed)

    if total_days > 0, do: completed / total_days, else: 0.0
  end

  # ── Parse Goal Frequency ───────────────────────────────

  @doc """
  Parse a goal frequency string like "3x/week", "daily", or "10x/month".

  Returns `{:ok, count, period}` or `:error`.
  """
  @spec parse_goal_frequency(String.t()) :: {:ok, pos_integer(), :week | :month} | :error
  def parse_goal_frequency("daily"), do: {:ok, 7, :week}

  def parse_goal_frequency(freq) when is_binary(freq) do
    cond do
      String.match?(freq, ~r/^\d+x\/week$/) ->
        [count | _] = String.split(freq, "x/")
        {:ok, String.to_integer(count), :week}

      String.match?(freq, ~r/^\d+x\/month$/) ->
        [count | _] = String.split(freq, "x/")
        {:ok, String.to_integer(count), :month}

      true ->
        :error
    end
  end
end
