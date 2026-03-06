defmodule Nora.Privacy.Rule do
  @moduledoc """
  Ecto schema for per-user privacy rule overrides.

  Each rule maps a data type to a privacy tier (shared, private, or strategic)
  for a specific user, overriding the application defaults.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User

  @valid_tiers ~w(shared private strategic)

  @type t :: %__MODULE__{
          id: integer() | nil,
          user_id: integer() | nil,
          data_type: String.t() | nil,
          tier: atom() | nil,
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  schema "privacy_rules" do
    field :data_type, :string
    field :tier, Ecto.Enum, values: [:shared, :private, :strategic]

    belongs_to :user, User

    timestamps(type: :utc_datetime)
  end

  @doc """
  Build a changeset for a privacy rule.
  """
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(%__MODULE__{} = rule, attrs) do
    rule
    |> cast(attrs, [:user_id, :data_type, :tier])
    |> validate_required([:user_id, :data_type, :tier])
    |> validate_inclusion(:tier, @valid_tiers |> Enum.map(&String.to_existing_atom/1))
    |> foreign_key_constraint(:user_id)
    |> unique_constraint([:user_id, :data_type],
      name: :privacy_rules_user_id_data_type_index,
      message: "has already been taken"
    )
  end
end
