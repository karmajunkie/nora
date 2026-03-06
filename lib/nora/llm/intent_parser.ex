defmodule Nora.LLM.IntentParser do
  @moduledoc """
  Shared utilities for parsing LLM responses into Intent structs.

  Provides the system prompt for intent parsing and JSON-to-Intent
  conversion used by all LLM provider implementations.
  """

  alias Nora.Orchestrator.Intent

  @valid_domains ~w(calendar tasks email meals family health finance social routines general unknown)

  @doc """
  Returns the system prompt used for intent parsing.

  Instructs the LLM to return structured JSON with domain, action,
  entities, confidence, and context_needed fields.
  """
  @spec system_prompt() :: String.t()
  def system_prompt do
    """
    You are an intent parser for a family assistant. Analyze the user's message and return ONLY a JSON object with these fields:

    - "domain": one of #{inspect(@valid_domains)}
    - "action": the specific action (e.g., "create", "list", "update", "delete", "query", "unknown")
    - "entities": a map of extracted entities relevant to the action (e.g., {"title": "Dentist", "date": "tomorrow"})
    - "confidence": a float between 0.0 and 1.0 indicating how confident you are in the parsed intent
    - "context_needed": boolean, true if the message is ambiguous and you need more context to understand it

    Rules:
    - Return ONLY valid JSON, no markdown, no explanation, no code fences
    - If the intent is unclear, set domain to "unknown", confidence below 0.5, and context_needed to true
    - Extract as many relevant entities as possible (dates, times, names, titles, amounts, etc.)
    - For conversational/greeting messages, use domain "general" with action "chat"
    """
  end

  @doc """
  Parse a JSON string from an LLM response into an Intent struct.

  Returns `{:ok, %Intent{}}` on success or `{:error, {:parse_error, reason}}` on failure.
  """
  @spec parse_json(String.t(), String.t()) :: {:ok, Intent.t()} | {:error, {:parse_error, term()}}
  def parse_json(json_string, raw_text) do
    case Jason.decode(json_string) do
      {:ok, map} when is_map(map) ->
        intent =
          Intent.new(%{
            domain: parse_atom(map["domain"]),
            action: parse_atom(map["action"]),
            entities: map["entities"] || %{},
            confidence: parse_float(map["confidence"]),
            context_needed: map["context_needed"] == true,
            raw_text: raw_text
          })

        {:ok, intent}

      {:ok, _} ->
        {:error, {:parse_error, "expected JSON object, got something else"}}

      {:error, reason} ->
        {:error, {:parse_error, reason}}
    end
  end

  defp parse_atom(nil), do: :unknown

  defp parse_atom(value) when is_binary(value) do
    String.to_existing_atom(value)
  rescue
    ArgumentError -> String.to_atom(value)
  end

  defp parse_atom(_), do: :unknown

  defp parse_float(nil), do: 0.0
  defp parse_float(value) when is_float(value), do: value
  defp parse_float(value) when is_integer(value), do: value / 1
  defp parse_float(_), do: 0.0
end
