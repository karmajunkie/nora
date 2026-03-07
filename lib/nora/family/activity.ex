defmodule Nora.Family.Activity do
  @moduledoc """
  Ecto schema for recurring family member activities.

  Activities represent regularly scheduled commitments for family members
  (e.g., soccer practice, piano lessons, school). Each activity belongs
  to a family member and has a day-of-week, time range, and optional
  recurrence pattern.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Family.Member

  @type t :: %__MODULE__{}

  @valid_days ~w(monday tuesday wednesday thursday friday saturday sunday)

  schema "family_activities" do
    belongs_to :member, Member

    field :name, :string
    field :day_of_week, :string
    field :start_time, :time
    field :end_time, :time
    field :location, :string
    field :recurrence, :string, default: "weekly"
    field :notes, :string

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(member_id name day_of_week start_time end_time)a
  @optional_fields ~w(location recurrence notes)a

  @doc """
  Changeset for creating or updating a family activity.

  Validates required fields and ensures day_of_week is a valid day name.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(activity, attrs) do
    activity
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_inclusion(:day_of_week, @valid_days)
    |> validate_time_order()
  end

  defp validate_time_order(changeset) do
    start_time = get_field(changeset, :start_time)
    end_time = get_field(changeset, :end_time)

    if start_time && end_time && Time.compare(start_time, end_time) != :lt do
      add_error(changeset, :end_time, "must be after start time")
    else
      changeset
    end
  end
end
