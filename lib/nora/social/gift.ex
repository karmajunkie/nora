defmodule Nora.Social.Gift do
  @moduledoc """
  Ecto schema for gifts.

  Tracks gifts given to contacts with occasion, date, description,
  and whether it was well received. Gift data defaults to `:private`
  privacy tier.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User
  alias Nora.Social.Contact

  @type t :: %__MODULE__{}

  schema "gifts" do
    belongs_to :contact, Contact
    belongs_to :user, User

    field :occasion, :string
    field :date, :date
    field :description, :string
    field :well_received, :boolean
    field :notes, :string
    field :privacy_tier, Ecto.Enum, values: [:shared, :private, :strategic], default: :private

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(contact_id description)a
  @optional_fields ~w(user_id occasion date well_received notes privacy_tier)a

  @doc """
  Changeset for creating or updating a gift.

  Requires `contact_id` and `description`.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(gift, attrs) do
    gift
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> foreign_key_constraint(:contact_id)
    |> foreign_key_constraint(:user_id)
  end
end
