defmodule Nora.Settings do
  @moduledoc """
  Context module for system-wide configuration.

  Provides CRUD operations for persistent system configuration values
  stored in the database. Used by the setup wizard and settings management.
  """

  import Ecto.Query

  alias Nora.Repo
  alias Nora.Settings.SystemConfig

  @doc """
  Get a system config value by key. Returns nil if not found.
  """
  @spec get(String.t()) :: String.t() | nil
  def get(key) do
    SystemConfig
    |> where([c], c.key == ^key)
    |> select([c], c.value)
    |> Repo.one()
  end

  @doc """
  Get a system config value by key with a default fallback.
  """
  @spec get(String.t(), String.t() | nil) :: String.t() | nil
  def get(key, default) do
    get(key) || default
  end

  @doc """
  Set a system config value. Creates or updates the entry.
  """
  @spec put(String.t(), String.t() | nil) ::
          {:ok, SystemConfig.t()} | {:error, Ecto.Changeset.t()}
  def put(key, value) do
    case Repo.get_by(SystemConfig, key: key) do
      nil ->
        %SystemConfig{}
        |> SystemConfig.changeset(%{key: key, value: value})
        |> Repo.insert()

      existing ->
        existing
        |> SystemConfig.changeset(%{value: value})
        |> Repo.update()
    end
  end

  @doc """
  Set multiple config values at once.
  """
  @spec put_many(map()) :: :ok
  def put_many(config_map) when is_map(config_map) do
    Enum.each(config_map, fn {key, value} ->
      {:ok, _} = put(to_string(key), value)
    end)
  end

  @doc """
  Get all system config entries as a map.
  """
  @spec all() :: map()
  def all do
    SystemConfig
    |> select([c], {c.key, c.value})
    |> Repo.all()
    |> Map.new()
  end

  @doc """
  Delete a system config entry by key.
  """
  @spec delete(String.t()) :: :ok
  def delete(key) do
    SystemConfig
    |> where([c], c.key == ^key)
    |> Repo.delete_all()

    :ok
  end

  @doc """
  Check if the initial setup has been completed.

  Returns true if there are any users in the system.
  """
  @spec setup_completed?() :: boolean()
  def setup_completed? do
    Nora.Accounts.User
    |> Repo.exists?()
  end

  @doc """
  Apply stored system configs to the application environment.

  Called at application startup to load persistent config from the database.
  """
  @spec load_into_app_env() :: :ok
  def load_into_app_env do
    configs = all()

    if name = configs["assistant_name"] do
      Application.put_env(:nora, :assistant_name, name)
    end

    if lat = configs["location_lat"] do
      lon = configs["location_lon"] || "0.0"

      Application.put_env(:nora, :location, %{
        lat: String.to_float(lat),
        lon: String.to_float(lon)
      })
    end

    :ok
  end
end
