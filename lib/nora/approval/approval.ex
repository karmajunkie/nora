defmodule Nora.Approval.Approval do
  @moduledoc """
  Ecto schema for approval records.

  All agent-proposed actions flow through the approval system before execution.
  Each approval tracks the proposing agent, action details, current status,
  optional delegation to another household member, and expiration.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  @statuses [:pending, :approved, :modified, :rejected, :delegated, :expired]

  schema "approvals" do
    belongs_to :user, User
    belongs_to :delegate, User, foreign_key: :delegated_to

    field :agent, :string
    field :action_type, :string
    field :payload, :map
    field :status, Ecto.Enum, values: @statuses
    field :responded_at, :utc_datetime
    field :expires_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(user_id agent action_type payload status)a
  @optional_fields ~w(delegated_to responded_at expires_at)a

  @doc "Changeset for creating or updating an approval."
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(approval, attrs) do
    approval
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> foreign_key_constraint(:user_id)
    |> foreign_key_constraint(:delegated_to)
  end
end
