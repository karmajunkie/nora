defmodule Nora.Preferences do
  @moduledoc """
  Context module for user preferences.

  Provides CRUD operations for per-user preferences organized by category
  and key. Preferences are private (only visible to the owning user).
  """

  import Ecto.Query

  alias Nora.Preferences.Preference
  alias Nora.Repo

  @doc """
  List all preferences for a user.
  """
  @spec list_preferences(integer()) :: [Preference.t()]
  def list_preferences(user_id) do
    Preference
    |> where([p], p.user_id == ^user_id)
    |> order_by([p], asc: p.category, asc: p.key)
    |> Repo.all()
  end

  @doc """
  Get a preference by ID. Returns nil if not found.
  """
  @spec get_preference(integer()) :: Preference.t() | nil
  def get_preference(id) do
    Repo.get(Preference, id)
  end

  @doc """
  Create a new preference.
  """
  @spec create_preference(map()) :: {:ok, Preference.t()} | {:error, Ecto.Changeset.t()}
  def create_preference(attrs) do
    %Preference{}
    |> Preference.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Update an existing preference.
  """
  @spec update_preference(Preference.t(), map()) ::
          {:ok, Preference.t()} | {:error, Ecto.Changeset.t()}
  def update_preference(%Preference{} = preference, attrs) do
    preference
    |> Preference.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Delete a preference.
  """
  @spec delete_preference(Preference.t()) :: {:ok, Preference.t()} | {:error, Ecto.Changeset.t()}
  def delete_preference(%Preference{} = preference) do
    Repo.delete(preference)
  end

  @doc """
  Return a changeset for a preference (used for forms).
  """
  @spec change_preference(Preference.t(), map()) :: Ecto.Changeset.t()
  def change_preference(%Preference{} = preference, attrs \\ %{}) do
    Preference.changeset(preference, attrs)
  end
end
