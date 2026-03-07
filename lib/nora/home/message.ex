defmodule Nora.Home.Message do
  @moduledoc """
  Ecto schema for home display message board messages.

  Messages are posted by household members or the assistant and appear
  on the shared home display. They can optionally expire after a given time.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  schema "home_messages" do
    belongs_to :user, User

    field :content, :string
    field :posted_at, :utc_datetime
    field :expires_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(content posted_at)a
  @optional_fields ~w(user_id expires_at)a

  @doc """
  Changeset for creating or updating a home message.
  """
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(%__MODULE__{} = message, attrs) do
    message
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_length(:content, min: 1, max: 500)
  end
end
