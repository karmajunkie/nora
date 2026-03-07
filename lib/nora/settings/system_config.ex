defmodule Nora.Settings.SystemConfig do
  @moduledoc """
  Ecto schema for system-wide configuration key-value pairs.

  Stores persistent configuration values that survive application restarts,
  such as API keys, assistant name, location, and integration settings.
  These are set during the setup wizard and can be updated later.
  """

  use Ecto.Schema

  import Ecto.Changeset

  @type t :: %__MODULE__{}

  schema "system_configs" do
    field :key, :string
    field :value, :string
    field :encrypted, :boolean, default: false

    timestamps(type: :utc_datetime)
  end

  @doc """
  Changeset for creating or updating a system config entry.
  """
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(config, attrs) do
    config
    |> cast(attrs, [:key, :value, :encrypted])
    |> validate_required([:key])
    |> unique_constraint(:key)
  end
end
