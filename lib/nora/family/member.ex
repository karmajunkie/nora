defmodule Nora.Family.Member do
  @moduledoc """
  Ecto schema for family members.

  Family members represent people in the household (children, spouse, etc.)
  tracked for scheduling, activity coordination, and school email parsing.
  Each member belongs to the user who created them but is shared data by
  default (accessible to all household members).
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  schema "family_members" do
    belongs_to :user, User

    field :name, :string
    field :relationship, :string
    field :school, :string
    field :grade, :string
    field :dietary_constraints, {:array, :string}, default: []
    field :notes, :string
    field :privacy_tier, Ecto.Enum, values: [:shared, :private, :strategic], default: :shared

    has_many :activities, Nora.Family.Activity, foreign_key: :member_id

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(user_id name relationship)a
  @optional_fields ~w(school grade dietary_constraints notes privacy_tier)a

  @doc """
  Changeset for creating or updating a family member.

  Validates required fields (user_id, name, relationship) and casts optional fields.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(member, attrs) do
    member
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_inclusion(:relationship, ~w(child spouse parent sibling other))
  end
end
