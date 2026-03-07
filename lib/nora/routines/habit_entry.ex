defmodule Nora.Routines.HabitEntry do
  @moduledoc """
  Schema for individual habit check-in entries.

  Each entry records whether a habit was completed on a given date,
  with optional notes. There is a unique constraint on `{habit_id, date}`
  to ensure only one entry per habit per day.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Routines.Habit

  @type t :: %__MODULE__{}

  schema "habit_entries" do
    belongs_to :habit, Habit

    field :date, :date
    field :completed, :boolean, default: false
    field :notes, :string

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(date)a
  @optional_fields ~w(completed notes)a

  @doc """
  Changeset for creating or updating a habit entry.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(entry, attrs) do
    entry
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> unique_constraint([:habit_id, :date])
  end
end
