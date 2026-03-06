defmodule Nora.Conversations.Conversation do
  @moduledoc """
  Ecto schema for conversation messages between users and the assistant.

  Tracks all inbound and outbound messages across channels (SMS, voice, web),
  along with the parsed intent for each message.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  schema "conversations" do
    belongs_to :user, User

    field :channel, Ecto.Enum, values: [:sms, :voice, :web, :api]
    field :direction, Ecto.Enum, values: [:inbound, :outbound]
    field :content, :string
    field :intent, :map

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(user_id channel direction content)a
  @optional_fields ~w(intent)a

  @doc "Changeset for creating or updating a conversation message."
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(conversation, attrs) do
    conversation
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> foreign_key_constraint(:user_id)
  end
end
