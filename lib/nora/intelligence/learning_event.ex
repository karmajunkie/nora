defmodule Nora.Intelligence.LearningEvent do
  @moduledoc """
  Ecto schema for learning events.

  Tracks signals that inform preference learning: approval responses,
  meal ratings, scheduling choices, and other user interactions.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  schema "learning_events" do
    belongs_to :user, User

    field :event_type, :string
    field :domain, :string
    field :payload, :string, default: "{}"
    field :source_id, :integer
    field :source_type, :string

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(user_id event_type domain)a
  @optional_fields ~w(payload source_id source_type)a

  @doc "Changeset for creating a learning event."
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(event, attrs) do
    event
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> foreign_key_constraint(:user_id)
  end
end
