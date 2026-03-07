defmodule Nora.Email.Message do
  @moduledoc """
  Ecto schema for cached email messages.

  Emails are fetched from Gmail and stored locally for triage,
  action item extraction, and reply tracking. Each email belongs
  to a user and has a tier that determines notification urgency.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  schema "emails" do
    belongs_to :user, User

    field :gmail_id, :string
    field :from, :string
    field :to, :string
    field :subject, :string
    field :snippet, :string
    field :tier, Ecto.Enum, values: [:"1", :"2", :"3", :ignored]
    field :label_ids, {:array, :string}, default: []
    field :action_items, :map, default: %{}
    field :needs_reply, :boolean, default: false
    field :last_reply_at, :utc_datetime
    field :thread_id, :string
    field :direction, Ecto.Enum, values: [:inbound, :outbound], default: :inbound
    field :nudge_sent_at, :utc_datetime
    field :processed_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(user_id gmail_id from)a
  @optional_fields ~w(to subject snippet tier label_ids action_items needs_reply last_reply_at thread_id direction nudge_sent_at processed_at)a

  @doc """
  Changeset for creating or updating an email message.

  Validates required fields (user_id, gmail_id, from) and casts optional fields.
  Enforces uniqueness on gmail_id per user.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(message, attrs) do
    message
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> unique_constraint([:user_id, :gmail_id])
  end
end
