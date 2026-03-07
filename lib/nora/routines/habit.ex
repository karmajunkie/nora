defmodule Nora.Routines.Habit do
  @moduledoc """
  Schema for personal habit tracking.

  Habits are private (per-user) and track a goal frequency (e.g., "3x/week"),
  current and best streaks, and a backoff count for smart notification
  throttling. After 5 consecutive ignored check-ins, Nora asks to pause.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  schema "habits" do
    belongs_to :user, User

    field :name, :string
    field :goal_frequency, :string
    field :current_streak, :integer, default: 0
    field :best_streak, :integer, default: 0
    field :active, :boolean, default: true
    field :backoff_count, :integer, default: 0
    field :privacy_tier, Ecto.Enum, values: [:shared, :private, :strategic], default: :private

    has_many :entries, Nora.Routines.HabitEntry

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(name goal_frequency)a
  @optional_fields ~w(current_streak best_streak active backoff_count privacy_tier)a

  @doc """
  Changeset for creating or updating a habit.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(habit, attrs) do
    habit
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_number(:current_streak, greater_than_or_equal_to: 0)
    |> validate_number(:best_streak, greater_than_or_equal_to: 0)
    |> validate_number(:backoff_count, greater_than_or_equal_to: 0)
  end
end
