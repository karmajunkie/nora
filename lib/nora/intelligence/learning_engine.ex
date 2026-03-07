defmodule Nora.Intelligence.LearningEngine do
  @moduledoc """
  GenServer that makes the assistant smarter over time.

  Tracks approval/rejection patterns, manages confidence scores,
  and provides preference lookups for other agents. Subscribes to
  approval events via PubSub to learn from user decisions.

  Agents query the LearningEngine before making suggestions:

      LearningEngine.get_preferences(user_id, "meal")

  """

  use GenServer

  require Logger

  alias Nora.Intelligence.LearningEvent
  alias Nora.Preferences
  alias Nora.Repo

  @confidence_boost 0.1
  @confidence_penalty 0.15
  @initial_confidence 0.3
  @min_confidence_threshold 0.1

  # ── Public API ──────────────────────────────────────────────

  @doc "Start the Learning Engine."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  @doc "Get active preferences for a user and category."
  @spec get_preferences(integer(), String.t()) :: [Preferences.Preference.t()]
  def get_preferences(user_id, category) do
    Preferences.list_preferences(user_id, category)
  end

  @doc "Record a learning signal (event) for later analysis."
  @spec record_signal(integer(), String.t(), String.t(), map()) :: :ok
  def record_signal(user_id, event_type, domain, payload \\ %{}) do
    %LearningEvent{}
    |> LearningEvent.changeset(%{
      user_id: user_id,
      event_type: event_type,
      domain: domain,
      payload: Jason.encode!(payload)
    })
    |> Repo.insert!()

    :ok
  end

  @doc "Boost a preference's confidence score."
  @spec boost_confidence(integer(), float()) ::
          {:ok, Preferences.Preference.t()} | {:error, term()}
  def boost_confidence(preference_id, amount \\ @confidence_boost) do
    pref = Preferences.get_preference(preference_id)

    if pref do
      new_confidence = min(pref.confidence + amount, 1.0)
      Preferences.update_preference(pref, %{confidence: new_confidence})
    else
      {:error, :not_found}
    end
  end

  @doc "Reduce a preference's confidence. Soft-deletes if below threshold."
  @spec reduce_confidence(integer(), float()) ::
          {:ok, Preferences.Preference.t()} | {:error, term()}
  def reduce_confidence(preference_id, amount \\ @confidence_penalty) do
    pref = Preferences.get_preference(preference_id)

    if pref do
      new_confidence = max(pref.confidence - amount, 0.0)

      if new_confidence < @min_confidence_threshold do
        Preferences.soft_delete_preference(pref)
      else
        Preferences.update_preference(pref, %{confidence: new_confidence})
      end
    else
      {:error, :not_found}
    end
  end

  @doc """
  Learn from an approval decision.

  When a user approves an action, confidence increases for that preference.
  When rejected, confidence decreases. Creates new learned preferences
  on first approval. Respects soft-deleted preferences (won't re-learn).
  """
  @spec learn_from_approval(map()) :: :ok
  def learn_from_approval(%{user_id: user_id, agent: agent, action_type: action_type} = approval) do
    record_signal(user_id, "approval_#{approval.status}", agent, %{action_type: action_type})

    user_id
    |> Preferences.get_preference_by(agent, action_type)
    |> apply_learning(approval)
  end

  # ── GenServer Callbacks ─────────────────────────────────────

  @impl true
  def init(_opts) do
    Logger.info("Learning Engine started")
    {:ok, %{}}
  end

  # ── Private Helpers ─────────────────────────────────────────

  defp apply_learning(%{deleted_at: deleted_at}, _approval) when not is_nil(deleted_at), do: :ok

  defp apply_learning(%{id: id}, %{status: :approved}) do
    boost_confidence(id)
    :ok
  end

  defp apply_learning(%{id: id}, %{status: :rejected}) do
    reduce_confidence(id)
    :ok
  end

  defp apply_learning(%{}, _approval), do: :ok

  defp apply_learning(nil, %{status: :approved} = approval) do
    create_initial_preference(approval)
    :ok
  end

  defp apply_learning(nil, _approval), do: :ok

  defp create_initial_preference(%{user_id: user_id, agent: agent, action_type: action_type}) do
    unless Preferences.recently_deleted?(user_id, agent, action_type) do
      Preferences.create_preference(%{
        user_id: user_id,
        category: agent,
        key: action_type,
        value: "approved",
        confidence: @initial_confidence,
        source: "learned"
      })
    end
  end
end
