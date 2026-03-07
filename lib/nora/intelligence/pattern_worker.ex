defmodule Nora.Intelligence.PatternWorker do
  @moduledoc """
  Oban worker that periodically analyzes learning events for recurring patterns.

  Runs daily at 3 AM. Groups recent learning events by domain, sends them
  to the LLM for pattern detection, and stores discovered patterns as
  preferences with source "pattern".

  Example detected pattern: "You order takeout every other Friday."
  """

  use Oban.Worker,
    queue: :intelligence,
    max_attempts: 3

  require Logger

  import Ecto.Query

  alias Nora.Intelligence.LearningEvent
  alias Nora.LLM
  alias Nora.Preferences
  alias Nora.Repo

  @lookback_days 30

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"user_id" => user_id}}) do
    events = recent_events(user_id)

    if events == [] do
      Logger.debug("PatternWorker: no events for user #{user_id}")
      :ok
    else
      analyze_patterns(user_id, events)
    end
  end

  defp recent_events(user_id) do
    cutoff = DateTime.add(DateTime.utc_now(), -@lookback_days * 86_400, :second)

    LearningEvent
    |> where([e], e.user_id == ^user_id and e.inserted_at > ^cutoff)
    |> order_by([e], desc: e.inserted_at)
    |> Repo.all()
  end

  defp analyze_patterns(user_id, events) do
    summary = summarize_events(events)

    prompt = """
    Analyze these user interaction events and identify recurring behavioral patterns.
    Return a JSON array of patterns found. Each pattern should have:
    - "category": the domain (e.g., "meals", "calendar", "tasks")
    - "key": a snake_case identifier for the pattern
    - "value": a human-readable description
    - "confidence": a float 0.0-1.0 indicating pattern strength

    Events summary:
    #{summary}

    Return ONLY a valid JSON array. If no patterns found, return [].
    """

    case LLM.chat(prompt,
           system_prompt: "You are a pattern analysis assistant. Output only valid JSON."
         ) do
      {:ok, response} ->
        process_llm_patterns(user_id, response)

      {:error, reason} ->
        Logger.warning("PatternWorker LLM error: #{inspect(reason)}")
        :ok
    end
  end

  defp summarize_events(events) do
    events
    |> Enum.group_by(& &1.domain)
    |> Enum.map_join("\n\n", fn {domain, domain_events} ->
      types =
        domain_events
        |> Enum.frequencies_by(& &1.event_type)
        |> Enum.map_join("\n", fn {type, count} -> "  #{type}: #{count} times" end)

      "Domain: #{domain}\n#{types}"
    end)
  end

  defp process_llm_patterns(user_id, response) do
    case Jason.decode(response) do
      {:ok, patterns} when is_list(patterns) ->
        Enum.each(patterns, &store_pattern(user_id, &1))
        :ok

      {:ok, _} ->
        Logger.warning("PatternWorker: unexpected LLM response format")
        :ok

      {:error, _} ->
        Logger.warning("PatternWorker: failed to parse LLM JSON response")
        :ok
    end
  end

  defp store_pattern(user_id, %{"category" => category, "key" => key} = pattern)
       when is_binary(category) and is_binary(key) do
    unless Preferences.recently_deleted?(user_id, category, key) do
      Preferences.upsert_preference(%{
        user_id: user_id,
        category: category,
        key: key,
        value: pattern["value"] || "",
        confidence: pattern["confidence"] || 0.5,
        source: "pattern"
      })
    end
  end

  defp store_pattern(_user_id, _pattern), do: :ok
end
