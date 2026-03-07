defmodule Nora.Channels.Transcription do
  @moduledoc """
  Facade module for transcription provider access.

  Delegates all calls to the provider configured via
  `config :nora, :transcription_provider`. This allows transparent
  swapping of providers (OpenAI Whisper, Local faster-whisper, Mock)
  without changing calling code.

  Supports an optional fallback provider: if the primary provider fails
  and a fallback is configured via `config :nora, :transcription_fallback_provider`,
  the fallback will be tried automatically.
  """

  alias Nora.Config

  require Logger

  @doc """
  Transcribe audio binary data to text.

  Delegates to the configured transcription provider's `transcribe/2` callback.
  If the primary provider fails and a fallback provider is configured,
  the fallback will be attempted.
  """
  @spec transcribe(binary(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def transcribe(audio_data, opts \\ []) do
    provider = Config.transcription_provider()

    case provider.transcribe(audio_data, opts) do
      {:ok, _text} = success ->
        success

      {:error, reason} = error ->
        case Config.transcription_fallback_provider() do
          nil ->
            error

          fallback ->
            Logger.warning("Primary transcription failed (#{inspect(reason)}), trying fallback")

            fallback.transcribe(audio_data, opts)
        end
    end
  end
end
