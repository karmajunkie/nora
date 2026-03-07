defmodule Nora.Health.Record do
  @moduledoc """
  Ecto schema for health records.

  Represents health-related items such as appointments, medications, and
  preventive care schedules. Each record belongs to a user and optionally
  to a family member. Health data defaults to `:private` privacy tier.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User
  alias Nora.Family.Member

  @type t :: %__MODULE__{}

  @record_types ~w(appointment medication preventive)

  schema "health_records" do
    belongs_to :user, User
    belongs_to :family_member, Member

    field :record_type, :string
    field :description, :string
    field :provider, :string
    field :last_date, :date
    field :next_date, :date
    field :frequency_days, :integer
    field :reminder_config, :string
    field :privacy_tier, Ecto.Enum, values: [:shared, :private, :strategic], default: :private

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(user_id record_type description)a
  @optional_fields ~w(family_member_id provider last_date next_date frequency_days reminder_config privacy_tier)a

  @doc """
  Changeset for creating or updating a health record.

  Requires `user_id`, `record_type`, and `description`.
  Record type must be one of: appointment, medication, preventive.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(record, attrs) do
    record
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_inclusion(:record_type, @record_types)
    |> validate_number(:frequency_days, greater_than: 0)
    |> foreign_key_constraint(:user_id)
    |> foreign_key_constraint(:family_member_id)
  end
end
