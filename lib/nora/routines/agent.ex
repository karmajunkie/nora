defmodule Nora.Routines.Agent do
  @moduledoc """
  GenServer agent for the routines and habits domain.

  Provides a public API for managing family routines (shared checklists)
  and personal habits (private, per-user). Handles streak tracking,
  backoff logic, and check-in recording.
  """

  use GenServer

  alias Nora.Routines

  require Logger

  # ── Public API ──────────────────────────────────────────

  @doc "Start the Routines Agent."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Create a routine.

  Returns `{:ok, routine}` or `{:error, changeset}`.
  """
  @spec create_routine(map()) :: {:ok, Routines.Routine.t()} | {:error, Ecto.Changeset.t()}
  def create_routine(attrs) do
    GenServer.call(__MODULE__, {:create_routine, attrs})
  end

  @doc """
  List all routines.

  Returns `{:ok, routines}`.
  """
  @spec list_routines() :: {:ok, [Routines.Routine.t()]}
  def list_routines do
    GenServer.call(__MODULE__, :list_routines)
  end

  @doc """
  Get a routine by ID.

  Returns `{:ok, routine}` or `{:error, :not_found}`.
  """
  @spec get_routine(integer()) :: {:ok, Routines.Routine.t()} | {:error, :not_found}
  def get_routine(routine_id) do
    GenServer.call(__MODULE__, {:get_routine, routine_id})
  end

  @doc """
  Update a routine by ID.

  Returns `{:ok, routine}` or `{:error, changeset | :not_found}`.
  """
  @spec update_routine(integer(), map()) ::
          {:ok, Routines.Routine.t()} | {:error, Ecto.Changeset.t() | :not_found}
  def update_routine(routine_id, attrs) do
    GenServer.call(__MODULE__, {:update_routine, routine_id, attrs})
  end

  @doc """
  Delete a routine by ID.

  Returns `{:ok, routine}` or `{:error, :not_found}`.
  """
  @spec delete_routine(integer()) :: {:ok, Routines.Routine.t()} | {:error, :not_found}
  def delete_routine(routine_id) do
    GenServer.call(__MODULE__, {:delete_routine, routine_id})
  end

  @doc """
  Create a habit for a user.

  Returns `{:ok, habit}` or `{:error, changeset}`.
  """
  @spec create_habit(integer(), map()) :: {:ok, Routines.Habit.t()} | {:error, Ecto.Changeset.t()}
  def create_habit(user_id, attrs) do
    GenServer.call(__MODULE__, {:create_habit, user_id, attrs})
  end

  @doc """
  List all habits for a user.

  Returns `{:ok, habits}`.
  """
  @spec list_habits(integer()) :: {:ok, [Routines.Habit.t()]}
  def list_habits(user_id) do
    GenServer.call(__MODULE__, {:list_habits, user_id})
  end

  @doc """
  Get a habit by ID.

  Returns `{:ok, habit}` or `{:error, :not_found}`.
  """
  @spec get_habit(integer()) :: {:ok, Routines.Habit.t()} | {:error, :not_found}
  def get_habit(habit_id) do
    GenServer.call(__MODULE__, {:get_habit, habit_id})
  end

  @doc """
  Record a check-in for a habit (Y/N response).

  Records the entry for today, updates streaks, and resets backoff
  if the user responded. Returns `{:ok, entry}` or `{:error, reason}`.
  """
  @spec record_check_in(integer(), boolean(), String.t() | nil) ::
          {:ok, Routines.HabitEntry.t()} | {:error, term()}
  def record_check_in(habit_id, completed, notes \\ nil) do
    GenServer.call(__MODULE__, {:record_check_in, habit_id, completed, notes})
  end

  @doc """
  Pause a habit (stop sending check-in reminders).

  Returns `{:ok, habit}` or `{:error, :not_found}`.
  """
  @spec pause_habit(integer()) :: {:ok, Routines.Habit.t()} | {:error, :not_found}
  def pause_habit(habit_id) do
    GenServer.call(__MODULE__, {:pause_habit, habit_id})
  end

  @doc """
  Resume a paused habit.

  Returns `{:ok, habit}` or `{:error, :not_found}`.
  """
  @spec resume_habit(integer()) :: {:ok, Routines.Habit.t()} | {:error, :not_found}
  def resume_habit(habit_id) do
    GenServer.call(__MODULE__, {:resume_habit, habit_id})
  end

  @doc """
  Get a summary for a habit including streak and completion rate.

  Returns `{:ok, summary_map}` or `{:error, :not_found}`.
  """
  @spec habit_summary(integer(), pos_integer()) :: {:ok, map()} | {:error, :not_found}
  def habit_summary(habit_id, weeks \\ 4) do
    GenServer.call(__MODULE__, {:habit_summary, habit_id, weeks})
  end

  # ── Callbacks ───────────────────────────────────────────

  @impl true
  def init(_opts) do
    {:ok, %{}}
  end

  @impl true
  def handle_call({:create_routine, attrs}, _from, state) do
    {:reply, Routines.create_routine(attrs), state}
  end

  @impl true
  def handle_call(:list_routines, _from, state) do
    {:reply, {:ok, Routines.list_routines()}, state}
  end

  @impl true
  def handle_call({:get_routine, id}, _from, state) do
    case Routines.get_routine(id) do
      nil -> {:reply, {:error, :not_found}, state}
      routine -> {:reply, {:ok, routine}, state}
    end
  end

  @impl true
  def handle_call({:update_routine, id, attrs}, _from, state) do
    case Routines.get_routine(id) do
      nil -> {:reply, {:error, :not_found}, state}
      routine -> {:reply, Routines.update_routine(routine, attrs), state}
    end
  end

  @impl true
  def handle_call({:delete_routine, id}, _from, state) do
    case Routines.get_routine(id) do
      nil -> {:reply, {:error, :not_found}, state}
      routine -> {:reply, Routines.delete_routine(routine), state}
    end
  end

  @impl true
  def handle_call({:create_habit, user_id, attrs}, _from, state) do
    {:reply, Routines.create_habit(Map.put(attrs, :user_id, user_id)), state}
  end

  @impl true
  def handle_call({:list_habits, user_id}, _from, state) do
    {:reply, {:ok, Routines.list_habits_for_user(user_id)}, state}
  end

  @impl true
  def handle_call({:get_habit, id}, _from, state) do
    case Routines.get_habit(id) do
      nil -> {:reply, {:error, :not_found}, state}
      habit -> {:reply, {:ok, habit}, state}
    end
  end

  @impl true
  def handle_call({:record_check_in, habit_id, completed, notes}, _from, state) do
    result = do_record_check_in(habit_id, completed, notes)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:pause_habit, id}, _from, state) do
    case Routines.get_habit(id) do
      nil -> {:reply, {:error, :not_found}, state}
      habit -> {:reply, Routines.pause_habit(habit), state}
    end
  end

  @impl true
  def handle_call({:resume_habit, id}, _from, state) do
    case Routines.get_habit(id) do
      nil -> {:reply, {:error, :not_found}, state}
      habit -> {:reply, Routines.resume_habit(habit), state}
    end
  end

  @impl true
  def handle_call({:habit_summary, habit_id, weeks}, _from, state) do
    case Routines.get_habit(habit_id) do
      nil ->
        {:reply, {:error, :not_found}, state}

      habit ->
        # Refresh streaks first
        {:ok, habit} = Routines.update_streaks(habit)

        summary = %{
          name: habit.name,
          goal_frequency: habit.goal_frequency,
          current_streak: habit.current_streak,
          best_streak: habit.best_streak,
          weekly_rate: Routines.weekly_completion_rate(habit.id, weeks),
          active: habit.active,
          backoff_count: habit.backoff_count
        }

        {:reply, {:ok, summary}, state}
    end
  end

  # ── Private ─────────────────────────────────────────────

  defp do_record_check_in(habit_id, completed, notes) do
    case Routines.get_habit(habit_id) do
      nil ->
        {:error, :not_found}

      habit ->
        today = Date.utc_today()
        entry_attrs = %{date: today, completed: completed, notes: notes}

        case Routines.record_habit_entry(habit, entry_attrs) do
          {:ok, entry} ->
            # User responded, so reset backoff
            Routines.reset_backoff(habit)
            # Refresh the habit (it may have been updated by reset_backoff)
            habit = Routines.get_habit(habit_id)
            Routines.update_streaks(habit)
            {:ok, entry}

          {:error, _} = error ->
            error
        end
    end
  end
end
