defmodule Nora.LLM do
  @moduledoc """
  Facade module for LLM provider access.

  Delegates all calls to the provider configured via
  `config :nora, :llm_provider`. This allows transparent
  swapping of providers (Anthropic, OpenAI, Ollama, Mock)
  without changing calling code.
  """

  alias Nora.Config
  alias Nora.Orchestrator.Intent

  @doc """
  Send a conversational chat message and receive a text response.

  Delegates to the configured LLM provider's `chat/2` callback.
  """
  @spec chat(String.t(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def chat(text, opts \\ []) do
    Config.llm_provider().chat(text, opts)
  end

  @doc """
  Parse user text into a structured intent.

  Delegates to the configured LLM provider's `parse_intent/2` callback.
  """
  @spec parse_intent(String.t(), keyword()) :: {:ok, Intent.t()} | {:error, term()}
  def parse_intent(text, opts \\ []) do
    Config.llm_provider().parse_intent(text, opts)
  end
end
