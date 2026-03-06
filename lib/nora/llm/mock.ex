defmodule Nora.LLM.Mock do
  @moduledoc """
  Mock LLM provider for testing.

  Returns configurable responses via options. When no options are given,
  returns sensible defaults. This is a static mock — for dynamic
  per-test expectations, use `Nora.LLM.MockProvider` (Mox).
  """

  @behaviour Nora.LLM.Provider

  alias Nora.Orchestrator.Intent

  @doc """
  Return a mock chat response.

  ## Options

    * `:response` - the text to return (default: a generic reply)
    * `:error` - if set, returns `{:error, value}` instead

  """
  @impl true
  @spec chat(String.t(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def chat(_text, opts \\ []) do
    cond do
      Keyword.has_key?(opts, :error) ->
        {:error, opts[:error]}

      Keyword.has_key?(opts, :response) ->
        {:ok, opts[:response]}

      true ->
        {:ok, "I'm here to help! What would you like me to do?"}
    end
  end

  @doc """
  Return a mock parsed intent.

  ## Options

    * `:intent` - the `%Intent{}` to return
    * `:error` - if set, returns `{:error, value}` instead

  """
  @impl true
  @spec parse_intent(String.t(), keyword()) :: {:ok, Intent.t()} | {:error, term()}
  def parse_intent(text, opts \\ []) do
    cond do
      Keyword.has_key?(opts, :error) ->
        {:error, opts[:error]}

      Keyword.has_key?(opts, :intent) ->
        {:ok, opts[:intent]}

      true ->
        {:ok,
         Intent.new(%{
           domain: :general,
           action: :chat,
           confidence: 0.5,
           raw_text: text
         })}
    end
  end
end
