defmodule Nora.Finance.Bill do
  @moduledoc """
  Ecto schema for bills.

  Represents a bill detected from email or manually entered.
  Bills default to `:shared` privacy tier so both household
  users can see them regardless of which inbox detected them.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User
  alias Nora.Email.Message

  @type t :: %__MODULE__{}

  @statuses ~w(pending paid overdue)

  schema "bills" do
    belongs_to :detected_in_user, User, foreign_key: :detected_in_user_id
    belongs_to :source_email, Message, foreign_key: :source_email_id

    field :payee, :string
    field :amount, :decimal
    field :due_date, :date
    field :status, :string, default: "pending"
    field :privacy_tier, Ecto.Enum, values: [:shared, :private, :strategic], default: :shared

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(detected_in_user_id payee amount)a
  @optional_fields ~w(source_email_id due_date status privacy_tier)a

  @doc """
  Changeset for creating or updating a bill.

  Requires `detected_in_user_id`, `payee`, and `amount`.
  Status must be one of: pending, paid, overdue.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(bill, attrs) do
    bill
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:amount, greater_than: 0)
    |> foreign_key_constraint(:detected_in_user_id)
    |> foreign_key_constraint(:source_email_id)
  end
end
