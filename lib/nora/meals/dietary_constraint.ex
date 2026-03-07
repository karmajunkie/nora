defmodule Nora.Meals.DietaryConstraint do
  @moduledoc """
  Ecto schema for dietary constraints.

  Dietary constraints can be associated with either a user or a family
  member (but not both). They represent allergies, preferences, or
  restrictions that meal planning must respect. Constraints are shared
  data, accessible to all household members.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User
  alias Nora.Family.Member

  @type t :: %__MODULE__{}

  @constraint_types ~w(allergy preference restriction)

  schema "dietary_constraints" do
    belongs_to :user, User
    belongs_to :family_member, Member

    field :constraint_type, :string
    field :description, :string

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(constraint_type description)a
  @optional_fields ~w(user_id family_member_id)a

  @doc """
  Changeset for creating or updating a dietary constraint.

  Validates required fields and ensures constraint_type is one of
  allergy, preference, or restriction. Either user_id or family_member_id
  must be provided (but not both).
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(constraint, attrs) do
    constraint
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_inclusion(:constraint_type, @constraint_types)
    |> validate_owner()
  end

  defp validate_owner(changeset) do
    user_id = get_field(changeset, :user_id)
    member_id = get_field(changeset, :family_member_id)

    cond do
      is_nil(user_id) and is_nil(member_id) ->
        add_error(changeset, :user_id, "either user_id or family_member_id must be provided")

      not is_nil(user_id) and not is_nil(member_id) ->
        add_error(changeset, :user_id, "cannot set both user_id and family_member_id")

      true ->
        changeset
    end
  end
end
