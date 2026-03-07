defmodule Nora.Config do
  @moduledoc """
  Centralized configuration access for the Nora application.

  All configurable values should be accessed through this module
  rather than calling `Application.get_env/3` directly in business logic.
  """

  @doc "The assistant's display name."
  @spec assistant_name() :: String.t()
  def assistant_name, do: Application.get_env(:nora, :assistant_name, "Nora")

  @doc "The assistant's personality configuration."
  @spec personality() :: map()
  def personality, do: Application.get_env(:nora, :personality, %{})

  @doc "The configured LLM provider module."
  @spec llm_provider() :: module()
  def llm_provider, do: Application.get_env(:nora, :llm_provider)

  @doc "The configured LLM model name."
  @spec llm_model() :: String.t() | nil
  def llm_model, do: Application.get_env(:nora, :llm_model)

  @doc "The configured triage LLM provider module (falls back to main provider)."
  @spec llm_triage_provider() :: module()
  def llm_triage_provider do
    Application.get_env(:nora, :llm_triage_provider, llm_provider())
  end

  @doc "The configured triage LLM model name (falls back to main model)."
  @spec llm_triage_model() :: String.t() | nil
  def llm_triage_model do
    Application.get_env(:nora, :llm_triage_model, llm_model())
  end

  @doc "The configured SMS provider module."
  @spec sms_provider() :: module()
  def sms_provider, do: Application.get_env(:nora, :sms_provider)

  @doc "Approval timeout in seconds (default: 8 hours)."
  @spec approval_timeout() :: integer()
  def approval_timeout, do: Application.get_env(:nora, :approval_timeout, 28_800)

  @doc "Email polling interval in minutes."
  @spec email_poll_interval() :: integer()
  def email_poll_interval, do: Application.get_env(:nora, :email_poll_interval, 5)

  @doc "The configured weather API provider module."
  @spec weather_api_provider() :: module()
  def weather_api_provider, do: Application.get_env(:nora, :weather_api_provider)

  @doc "The configured location for weather lookups."
  @spec location() :: %{lat: float(), lon: float()}
  def location, do: Application.get_env(:nora, :location, %{lat: 0.0, lon: 0.0})

  @doc "The configured transcription provider module."
  @spec transcription_provider() :: module()
  def transcription_provider, do: Application.get_env(:nora, :transcription_provider)

  @doc "The configured fallback transcription provider module (nil if not set)."
  @spec transcription_fallback_provider() :: module() | nil
  def transcription_fallback_provider do
    Application.get_env(:nora, :transcription_fallback_provider)
  end

  @doc "The configured Whisper model size for local transcription."
  @spec whisper_model() :: String.t()
  def whisper_model, do: Application.get_env(:nora, :whisper_model, "base")
end
