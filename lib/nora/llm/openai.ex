defmodule Nora.LLM.OpenAI do
  @moduledoc """
  LLM provider implementation for OpenAI's Chat Completions API.

  Uses Req to call the OpenAI API and parses responses into Intent
  structs. Supports configurable model selection and system prompts
  via the personality config.
  """

  @behaviour Nora.LLM.Provider

  alias Nora.Config
  alias Nora.LLM.IntentParser
  alias Nora.Orchestrator.Intent

  require Logger

  @api_url "https://api.openai.com/v1/chat/completions"
  @default_model "gpt-4o"

  # ── Public API ──────────────────────────────────────────────

  @doc """
  Send a conversational chat message to OpenAI and receive a text response.

  ## Options

    * `:model` - the model to use (default: `#{@default_model}`)
    * `:system_prompt` - override the default personality system prompt
    * `:temperature` - sampling temperature (default: 0.7)
    * `:max_tokens` - maximum response tokens (default: 1024)
    * `:req` - a pre-built `%Req.Request{}` for testing

  """
  @impl true
  @spec chat(String.t(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def chat(text, opts \\ []) do
    system_prompt = Keyword.get(opts, :system_prompt, default_system_prompt())

    body = %{
      model: Keyword.get(opts, :model, model()),
      messages: [
        %{role: "system", content: system_prompt},
        %{role: "user", content: text}
      ],
      max_tokens: Keyword.get(opts, :max_tokens, 1024),
      temperature: Keyword.get(opts, :temperature, 0.7)
    }

    case make_request(body, opts) do
      {:ok, %{status: 200, body: response_body}} ->
        extract_text(response_body)

      {:ok, %{status: status, body: response_body}} ->
        {:error, {:api_error, status, response_body}}

      {:error, exception} ->
        {:error, {:request_error, exception}}
    end
  end

  @doc """
  Parse user text into a structured intent using OpenAI.

  Sends the text with an intent-parsing system prompt and parses
  the JSON response into an `%Intent{}` struct.

  ## Options

  Same as `chat/2`, plus:

    * `:user_id` - the user ID for context (not currently used)
    * `:context` - conversation context for multi-turn parsing

  """
  @impl true
  @spec parse_intent(String.t(), keyword()) :: {:ok, Intent.t()} | {:error, term()}
  def parse_intent(text, opts \\ []) do
    body = %{
      model: Keyword.get(opts, :model, model()),
      messages: [
        %{role: "system", content: IntentParser.system_prompt()},
        %{role: "user", content: text}
      ],
      max_tokens: Keyword.get(opts, :max_tokens, 512),
      temperature: Keyword.get(opts, :temperature, 0.1)
    }

    case make_request(body, opts) do
      {:ok, %{status: 200, body: response_body}} ->
        response_body
        |> extract_text()
        |> parse_intent_text(text)

      {:ok, %{status: status, body: response_body}} ->
        {:error, {:api_error, status, response_body}}

      {:error, exception} ->
        {:error, {:request_error, exception}}
    end
  end

  # ── Private ─────────────────────────────────────────────────

  defp make_request(body, opts) do
    req = Keyword.get(opts, :req, default_req())

    req
    |> Req.merge(
      url: @api_url,
      method: :post,
      json: body,
      headers: [
        {"authorization", "Bearer #{api_key()}"}
      ]
    )
    |> Req.request()
  end

  defp default_req do
    Req.new(retry: :transient, max_retries: 2)
  end

  defp extract_text(%{"choices" => [%{"message" => %{"content" => content}} | _]}) do
    {:ok, content}
  end

  defp extract_text(body) do
    {:error, {:unexpected_response, body}}
  end

  defp parse_intent_text({:ok, json_text}, raw_text) do
    IntentParser.parse_json(json_text, raw_text)
  end

  defp parse_intent_text({:error, _} = error, _raw_text), do: error

  defp default_system_prompt do
    personality = Config.personality()
    Map.get(personality, :system_prompt, "You are a helpful assistant.")
  end

  defp model do
    Config.llm_model() || @default_model
  end

  defp api_key do
    Application.get_env(:nora, :openai_api_key, "")
  end
end
