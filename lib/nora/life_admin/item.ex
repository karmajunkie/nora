defmodule Nora.LifeAdmin.Item do
  @moduledoc """
  Ecto schema for life admin items.

  Represents obligations and tasks that agents feed into the LifeAdmin queue.
  Items are tracked by source agent, have optional deadlines and assigned users,
  and support escalation rules for nudge scheduling.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  @statuses ~w(pending in_progress completed expired)

  schema "life_admin_items" do
    belongs_to :assigned_user, User, foreign_key: :assigned_user_id

    field :source_agent, :string
    field :description, :string
    field :deadline, :utc_datetime
    field :status, :string, default: "pending"
    field :escalation_rules, :string
    field :completed_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(source_agent description)a
  @optional_fields ~w(deadline assigned_user_id status escalation_rules completed_at)a

  @doc """
  Changeset for creating or updating a life admin item.

  Requires `source_agent` and `description`. Status must be one of:
  pending, in_progress, completed, or expired.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(item, attrs) do
    item
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_inclusion(:status, @statuses)
    |> foreign_key_constraint(:assigned_user_id)
  end
end
