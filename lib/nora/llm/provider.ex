defmodule Nora.LLM.Provider do
  @moduledoc """
  Behaviour defining the provider-agnostic LLM interface.

  All LLM providers (Anthropic, OpenAI, Ollama, Mock) must implement
  this behaviour. The system routes through `Nora.LLM` which delegates
  to the configured provider module.
  """

  alias Nora.Orchestrator.Intent

  @doc """
  Send a conversational chat message and receive a text response.

  The `text` is the user's message. Options may include `:model`,
  `:system_prompt`, `:temperature`, and other provider-specific settings.
  """
  @callback chat(text :: String.t(), opts :: keyword()) ::
              {:ok, String.t()} | {:error, term()}

  @doc """
  Parse user text into a structured intent.

  Returns an `%Intent{}` struct representing the parsed domain, action,
  entities, and confidence level. Options may include `:user_id` and
  `:context` for multi-turn conversations.
  """
  @callback parse_intent(text :: String.t(), opts :: keyword()) ::
              {:ok, Intent.t()} | {:error, term()}
end
