defmodule Nora.Routines.Routine do
  @moduledoc """
  Schema for family routines.

  A routine is a recurring checklist (e.g., morning routine, weekly chores)
  that can be assigned to one or more household users. The `schedule` field
  holds a cron-like or day/time string, and `checklist_items` stores a
  JSON-encoded list of items.
  """

  use Ecto.Schema

  import Ecto.Changeset

  @type t :: %__MODULE__{}

  schema "routines" do
    field :name, :string
    field :schedule, :string
    field :checklist_items, :string, default: "[]"
    field :assigned_user_ids, :string, default: "[]"
    field :active, :boolean, default: true

    timestamps(type: :utc_datetime)
  end

  @required_fields ~w(name schedule)a
  @optional_fields ~w(checklist_items assigned_user_ids active)a

  @doc """
  Changeset for creating or updating a routine.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(routine, attrs) do
    routine
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
  end

  @doc """
  Decode checklist_items from JSON string to a list.
  """
  @spec decode_checklist_items(t()) :: [String.t()]
  def decode_checklist_items(%__MODULE__{checklist_items: items}) when is_binary(items) do
    case Jason.decode(items) do
      {:ok, list} when is_list(list) -> list
      _ -> []
    end
  end

  def decode_checklist_items(_), do: []

  @doc """
  Decode assigned_user_ids from JSON string to a list of integers.
  """
  @spec decode_assigned_user_ids(t()) :: [integer()]
  def decode_assigned_user_ids(%__MODULE__{assigned_user_ids: ids}) when is_binary(ids) do
    case Jason.decode(ids) do
      {:ok, list} when is_list(list) -> list
      _ -> []
    end
  end

  def decode_assigned_user_ids(_), do: []
end
