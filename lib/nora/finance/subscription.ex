defmodule Nora.Finance.Subscription do
  @moduledoc """
  Ecto schema for subscriptions.

  Tracks recurring charges detected from email patterns. Stores
  price history as a JSON-encoded array to detect price changes.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  @frequencies ~w(monthly annual)

  schema "subscriptions" do
    belongs_to :detected_in_user, User, foreign_key: :detected_in_user_id

    field :service_name, :string
    field :amount, :decimal
    field :frequency, :string, default: "monthly"
    field :last_charged_date, :date
    field :next_renewal_date, :date
    field :price_history, :string, default: "[]"

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(detected_in_user_id service_name amount)a
  @optional_fields ~w(frequency last_charged_date next_renewal_date price_history)a

  @doc """
  Changeset for creating or updating a subscription.

  Requires `detected_in_user_id`, `service_name`, and `amount`.
  Frequency must be one of: monthly, annual.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(subscription, attrs) do
    subscription
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_inclusion(:frequency, @frequencies)
    |> validate_number(:amount, greater_than: 0)
    |> unique_constraint([:service_name, :detected_in_user_id])
    |> foreign_key_constraint(:detected_in_user_id)
  end
end
