defmodule Nora.Email.VipSender do
  @moduledoc """
  Ecto schema for VIP email senders.

  VIP senders receive automatic tier classification (typically Tier 1 or 2)
  without needing LLM analysis. Categories include boss, school, spouse,
  close family, and key clients.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  schema "vip_senders" do
    belongs_to :user, User

    field :email_address, :string
    field :name, :string
    field :tier_override, Ecto.Enum, values: [:"1", :"2"]

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(user_id email_address)a
  @optional_fields ~w(name tier_override)a

  @doc """
  Changeset for creating or updating a VIP sender.

  Validates required fields (user_id, email_address) and enforces
  uniqueness on email_address per user.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(vip_sender, attrs) do
    vip_sender
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_format(:email_address, ~r/@/)
    |> unique_constraint([:user_id, :email_address])
  end
end
