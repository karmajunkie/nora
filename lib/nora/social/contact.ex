defmodule Nora.Social.Contact do
  @moduledoc """
  Ecto schema for contacts.

  Represents a person in the family's social network. Stores birthday,
  anniversary, dietary preferences, and configurable reminder advance
  notice. Contacts default to `:shared` privacy tier so all household
  users can see them.
  """

  use Ecto.Schema

  import Ecto.Changeset

  @type t :: %__MODULE__{}

  schema "contacts" do
    field :name, :string
    field :relationship, :string
    field :birthday, :date
    field :anniversary, :date
    field :dietary_preferences, :string
    field :notes, :string
    field :reminder_advance_days, :integer, default: 7
    field :privacy_tier, Ecto.Enum, values: [:shared, :private, :strategic], default: :shared

    has_many :gifts, Nora.Social.Gift

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(name)a
  @optional_fields ~w(relationship birthday anniversary dietary_preferences notes reminder_advance_days privacy_tier)a

  @doc """
  Changeset for creating or updating a contact.

  Requires `name`. Reminder advance days must be at least 0.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(contact, attrs) do
    contact
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_number(:reminder_advance_days, greater_than_or_equal_to: 0)
  end
end
