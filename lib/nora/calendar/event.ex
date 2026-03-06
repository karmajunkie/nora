defmodule Nora.Calendar.Event do
  @moduledoc """
  Ecto schema for cached calendar events.

  Events are synced from Google Calendar and stored locally for fast
  querying, conflict detection, and privacy-aware display. Each event
  belongs to a user and has a privacy tier that controls visibility
  to other household members.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Nora.Accounts.User

  @type t :: %__MODULE__{}

  schema "events" do
    belongs_to :user, User

    field :google_id, :string
    field :title, :string
    field :start_time, :utc_datetime
    field :end_time, :utc_datetime
    field :location, :string
    field :attendees, {:array, :string}, default: []
    field :recurrence, :string
    field :privacy_tier, Ecto.Enum, values: [:shared, :private, :strategic], default: :strategic
    field :synced_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(user_id title start_time end_time)a
  @optional_fields ~w(google_id location attendees recurrence privacy_tier synced_at)a

  @doc """
  Changeset for creating or updating an event.

  Validates required fields (user_id, title, start_time, end_time)
  and casts optional fields.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(event, attrs) do
    event
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
  end
end
