defmodule Nora.Preferences do
  @moduledoc """
  Context module for user preferences.

  Provides CRUD operations for per-user preferences organized by category
  and key. Preferences are private (only visible to the owning user).
  Supports soft-delete to prevent re-learning of deleted preferences.
  """

  import Ecto.Query

  alias Nora.Preferences.Preference
  alias Nora.Repo

  @doc """
  List all active (non-deleted) preferences for a user.
  """
  @spec list_preferences(integer()) :: [Preference.t()]
  def list_preferences(user_id) do
    Preference
    |> where([p], p.user_id == ^user_id and is_nil(p.deleted_at))
    |> order_by([p], asc: p.category, asc: p.key)
    |> Repo.all()
  end

  @doc """
  List active preferences for a user filtered by category.
  """
  @spec list_preferences(integer(), String.t()) :: [Preference.t()]
  def list_preferences(user_id, category) do
    Preference
    |> where([p], p.user_id == ^user_id and p.category == ^category and is_nil(p.deleted_at))
    |> order_by([p], asc: p.key)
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
  Find a specific preference by user, category, and key (including soft-deleted).
  """
  @spec get_preference_by(integer(), String.t(), String.t()) :: Preference.t() | nil
  def get_preference_by(user_id, category, key) do
    Preference
    |> where([p], p.user_id == ^user_id and p.category == ^category and p.key == ^key)
    |> Repo.one()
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
  Create or update a preference (upsert by user_id + category + key).
  """
  @spec upsert_preference(map()) :: {:ok, Preference.t()} | {:error, Ecto.Changeset.t()}
  def upsert_preference(attrs) do
    user_id = attrs[:user_id] || attrs["user_id"]
    category = attrs[:category] || attrs["category"]
    key = attrs[:key] || attrs["key"]

    case get_preference_by(user_id, category, key) do
      nil ->
        create_preference(attrs)

      existing ->
        update_preference(existing, attrs)
    end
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
  Soft-delete a preference by setting deleted_at.
  This prevents the Learning Engine from re-learning it.
  """
  @spec soft_delete_preference(Preference.t()) ::
          {:ok, Preference.t()} | {:error, Ecto.Changeset.t()}
  def soft_delete_preference(%Preference{} = preference) do
    update_preference(preference, %{deleted_at: DateTime.utc_now(:second)})
  end

  @doc """
  Hard-delete a preference.
  """
  @spec delete_preference(Preference.t()) :: {:ok, Preference.t()} | {:error, Ecto.Changeset.t()}
  def delete_preference(%Preference{} = preference) do
    Repo.delete(preference)
  end

  @doc """
  Check if a preference was recently soft-deleted (within the cooldown period).
  Used to prevent re-learning of deleted preferences.
  """
  @spec recently_deleted?(integer(), String.t(), String.t(), integer()) :: boolean()
  def recently_deleted?(user_id, category, key, cooldown_days \\ 30) do
    cutoff = DateTime.add(DateTime.utc_now(), -cooldown_days * 86_400, :second)

    Preference
    |> where(
      [p],
      p.user_id == ^user_id and p.category == ^category and p.key == ^key and
        not is_nil(p.deleted_at) and p.deleted_at > ^cutoff
    )
    |> Repo.exists?()
  end

  @doc """
  Decay confidence on all learned/pattern preferences older than the cutoff.
  Returns the number of updated records.
  """
  @spec decay_confidence(float(), integer()) :: {integer(), nil}
  def decay_confidence(decay_factor \\ 0.95, stale_days \\ 7) do
    cutoff = DateTime.add(DateTime.utc_now(), -stale_days * 86_400, :second)

    Preference
    |> where(
      [p],
      p.source in ["learned", "pattern"] and
        is_nil(p.deleted_at) and
        p.updated_at < ^cutoff and
        p.confidence > 0.1
    )
    |> Repo.update_all(
      set: [confidence: dynamic([p], fragment("? * ?", p.confidence, ^decay_factor))]
    )
  end

  @doc """
  Return a changeset for a preference (used for forms).
  """
  @spec change_preference(Preference.t(), map()) :: Ecto.Changeset.t()
  def change_preference(%Preference{} = preference, attrs \\ %{}) do
    Preference.changeset(preference, attrs)
  end
end
