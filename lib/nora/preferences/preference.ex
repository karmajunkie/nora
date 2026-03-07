defmodule Nora.Preferences.Preference do
  @moduledoc """
  Ecto schema for user preferences.

  Stores per-user preferences organized by category and key, with a confidence
  score indicating how certain the system is about the preference (1.0 = explicit
  user setting, lower values = learned from behavior).
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  @sources ~w(explicit learned pattern)

  schema "preferences" do
    belongs_to :user, User

    field :category, :string
    field :key, :string
    field :value, :string
    field :confidence, :float, default: 1.0
    field :source, :string, default: "explicit"
    field :deleted_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(user_id category key value)a
  @optional_fields ~w(confidence source deleted_at)a

  @doc "Changeset for creating or updating a preference."
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(preference, attrs) do
    preference
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_number(:confidence,
      greater_than_or_equal_to: 0.0,
      less_than_or_equal_to: 1.0
    )
    |> validate_inclusion(:source, @sources)
    |> foreign_key_constraint(:user_id)
    |> unique_constraint([:user_id, :category, :key],
      name: :preferences_user_id_category_key_index,
      message: "has already been taken"
    )
  end
end
