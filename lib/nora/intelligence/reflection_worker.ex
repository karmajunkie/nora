defmodule Nora.Intelligence.ReflectionWorker do
  @moduledoc """
  Oban worker that periodically batches recent conversations and asks
  the LLM "What patterns do you see?"

  Results are stored as candidate preferences with source "pattern"
  for user review. Runs weekly to avoid excessive LLM calls.
  """

  use Oban.Worker,
    queue: :intelligence,
    max_attempts: 3

  require Logger

  import Ecto.Query

  alias Nora.Conversations.Conversation
  alias Nora.LLM
  alias Nora.Preferences
  alias Nora.Repo

  @lookback_days 14

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"user_id" => user_id}}) do
    conversations = recent_conversations(user_id)

    if conversations == [] do
      Logger.debug("ReflectionWorker: no conversations for user #{user_id}")
      :ok
    else
      reflect_on_conversations(user_id, conversations)
    end
  end

  defp recent_conversations(user_id) do
    cutoff = DateTime.add(DateTime.utc_now(), -@lookback_days * 86_400, :second)

    Conversation
    |> where([c], c.user_id == ^user_id and c.inserted_at > ^cutoff and c.direction == :inbound)
    |> order_by([c], desc: c.inserted_at)
    |> limit(50)
    |> Repo.all()
  end

  defp reflect_on_conversations(user_id, conversations) do
    messages = Enum.map_join(conversations, "\n- ", & &1.content)

    prompt = """
    Review these recent user messages to a family assistant and identify behavioral patterns,
    preferences, or recurring themes. Return a JSON array of insights.

    Each insight should have:
    - "category": domain area (e.g., "meals", "health", "calendar", "tasks", "social")
    - "key": a snake_case identifier
    - "value": human-readable description of the pattern
    - "confidence": float 0.0-1.0 indicating how confident you are

    User messages:
    - #{messages}

    Return ONLY a valid JSON array. If no clear patterns, return [].
    """

    case LLM.chat(prompt,
           system_prompt: "You are a behavioral pattern analyst. Output only valid JSON."
         ) do
      {:ok, response} ->
        process_insights(user_id, response)

      {:error, reason} ->
        Logger.warning("ReflectionWorker LLM error: #{inspect(reason)}")
        :ok
    end
  end

  defp process_insights(user_id, response) do
    case Jason.decode(response) do
      {:ok, insights} when is_list(insights) ->
        Enum.each(insights, &store_insight(user_id, &1))
        :ok

      {:ok, _} ->
        Logger.warning("ReflectionWorker: unexpected LLM response format")
        :ok

      {:error, _} ->
        Logger.warning("ReflectionWorker: failed to parse LLM JSON response")
        :ok
    end
  end

  defp store_insight(user_id, %{"category" => category, "key" => key} = insight)
       when is_binary(category) and is_binary(key) do
    unless Preferences.recently_deleted?(user_id, category, key) do
      Preferences.upsert_preference(%{
        user_id: user_id,
        category: category,
        key: key,
        value: insight["value"] || "",
        confidence: insight["confidence"] || 0.4,
        source: "pattern"
      })
    end
  end

  defp store_insight(_user_id, _insight), do: :ok
end
