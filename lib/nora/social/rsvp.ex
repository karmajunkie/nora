defmodule Nora.Social.Rsvp do
  @moduledoc """
  Ecto schema for RSVPs.

  Tracks event invitations detected from email or manually entered.
  RSVPs default to `:shared` privacy tier so both household users
  can see them.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User
  alias Nora.Email.Message

  @type t :: %__MODULE__{}

  @statuses ~w(pending accepted declined)

  schema "rsvps" do
    belongs_to :user, User
    belongs_to :source_email, Message, foreign_key: :source_email_id

    field :event_name, :string
    field :host, :string
    field :date, :date
    field :deadline, :date
    field :status, :string, default: "pending"
    field :notes, :string
    field :privacy_tier, Ecto.Enum, values: [:shared, :private, :strategic], default: :shared

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(event_name)a
  @optional_fields ~w(user_id source_email_id host date deadline status notes privacy_tier)a

  @doc """
  Changeset for creating or updating an RSVP.

  Requires `event_name`. Status must be one of: pending, accepted, declined.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(rsvp, attrs) do
    rsvp
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_inclusion(:status, @statuses)
    |> foreign_key_constraint(:user_id)
    |> foreign_key_constraint(:source_email_id)
  end
end
