defmodule Nora.Intelligence.NudgeWorker do
  @moduledoc """
  Oban worker that generates predictive nudges based on learned preferences,
  seasonal context, and historical patterns.

  Evaluates LifeAdmin items, seasonal triggers, and user preferences to
  proactively suggest actions. Example: "School break next week — you
  haven't booked childcare."
  """

  use Oban.Worker,
    queue: :intelligence,
    max_attempts: 3

  require Logger

  alias Nora.Intelligence.Seasons
  alias Nora.LifeAdmin
  alias Nora.LLM
  alias Nora.Preferences

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"user_id" => user_id}}) do
    preferences = Preferences.list_preferences(user_id)

    if preferences == [] do
      Logger.debug("NudgeWorker: no preferences for user #{user_id}")
      :ok
    else
      generate_nudges(user_id, preferences)
    end
  end

  defp generate_nudges(user_id, preferences) do
    today = Date.utc_today()
    season = Seasons.season(today)
    triggers = Seasons.contextual_triggers(today)
    upcoming = Seasons.upcoming_holidays(today, 14)

    pref_summary =
      preferences
      |> Enum.filter(&(&1.confidence >= 0.5))
      |> Enum.map_join("\n", fn p ->
        "- [#{p.category}] #{p.key}: #{p.value} (confidence: #{p.confidence})"
      end)

    holiday_summary =
      Enum.map_join(upcoming, "\n", fn h -> "- #{h.name} on #{h.date}" end)

    prompt = """
    Based on the user's learned preferences and current context, suggest proactive nudges.
    Return a JSON array of nudge items. Each nudge should have:
    - "description": the actionable suggestion text
    - "source_agent": which domain agent should handle it (e.g., "health", "meals", "calendar")

    User preferences:
    #{pref_summary}

    Current context:
    - Season: #{season}
    - Seasonal triggers: #{inspect(triggers)}
    - Upcoming holidays:
    #{holiday_summary}

    Only suggest nudges that are actionable and relevant right now.
    Return ONLY a valid JSON array. If no nudges, return [].
    """

    case LLM.chat(prompt,
           system_prompt: "You are a proactive family assistant. Output only valid JSON."
         ) do
      {:ok, response} ->
        process_nudges(user_id, response)

      {:error, reason} ->
        Logger.warning("NudgeWorker LLM error: #{inspect(reason)}")
        :ok
    end
  end

  defp process_nudges(user_id, response) do
    case Jason.decode(response) do
      {:ok, nudges} when is_list(nudges) ->
        Enum.each(nudges, &create_nudge_item(user_id, &1))
        :ok

      {:ok, _} ->
        Logger.warning("NudgeWorker: unexpected LLM response format")
        :ok

      {:error, _} ->
        Logger.warning("NudgeWorker: failed to parse LLM JSON response")
        :ok
    end
  end

  defp create_nudge_item(user_id, %{"description" => description} = nudge)
       when is_binary(description) do
    LifeAdmin.add_item(%{
      description: description,
      source_agent: nudge["source_agent"] || "intelligence",
      assigned_user_id: user_id,
      status: "pending"
    })
  end

  defp create_nudge_item(_user_id, _nudge), do: :ok
end
