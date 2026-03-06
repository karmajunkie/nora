defmodule Nora.Tasks.Task do
  @moduledoc """
  Ecto schema for tasks synced from external services (Todoist, Asana).

  Tasks belong to a user and have a privacy tier controlling visibility
  to other household members. They can be assigned to or delegated by
  other users.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  schema "tasks" do
    belongs_to :user, User
    belongs_to :assignee, User, foreign_key: :assigned_to
    belongs_to :delegator, User, foreign_key: :delegated_by

    field :source, Ecto.Enum, values: [:todoist, :asana]
    field :external_id, :string
    field :title, :string
    field :description, :string
    field :priority, :integer, default: 4
    field :due_date, :date

    field :status, Ecto.Enum,
      values: [:pending, :in_progress, :completed, :cancelled],
      default: :pending

    field :privacy_tier, Ecto.Enum, values: [:shared, :private, :strategic], default: :private
    field :synced_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(user_id source title)a
  @optional_fields ~w(external_id description priority due_date status assigned_to delegated_by privacy_tier synced_at)a

  @doc """
  Changeset for creating or updating a task.

  Validates required fields (user_id, source, title) and constrains
  priority to 1-4 (Todoist convention: 1=urgent, 4=normal).
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(task, attrs) do
    task
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_number(:priority, greater_than_or_equal_to: 1, less_than_or_equal_to: 4)
    |> unique_constraint([:source, :external_id])
  end
end
