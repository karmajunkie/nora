defmodule Nora.Accounts.OAuthToken do
  @moduledoc """
  Ecto schema for storing OAuth tokens per user and provider.

  Access tokens and refresh tokens are encrypted at rest using
  AES-256-GCM via `Nora.Accounts.EncryptedField`.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.EncryptedField
  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  schema "user_oauth_tokens" do
    belongs_to :user, User

    field :provider, Ecto.Enum, values: [:google, :asana]
    field :access_token, EncryptedField
    field :refresh_token, EncryptedField
    field :token_type, :string, default: "Bearer"
    field :expires_at, :utc_datetime
    field :scopes, {:array, :string}, default: []

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(user_id provider access_token)a
  @optional_fields ~w(refresh_token token_type expires_at scopes)a

  @doc "Changeset for creating or updating an OAuth token."
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(token, attrs) do
    token
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> unique_constraint([:user_id, :provider])
  end

  @doc "Returns whether this token has expired."
  @spec expired?(t()) :: boolean()
  def expired?(%__MODULE__{expires_at: nil}), do: false

  def expired?(%__MODULE__{expires_at: expires_at}) do
    DateTime.before?(expires_at, DateTime.utc_now())
  end
end
