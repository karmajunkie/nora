defmodule Nora.Channels.TranscriptionProvider do
  @moduledoc """
  Behaviour defining the transcription provider interface.

  All transcription providers (OpenAI Whisper, Local faster-whisper, Mock)
  must implement this behaviour. The system routes through
  `Nora.Channels.Transcription` which delegates to the configured provider.
  """

  @doc """
  Transcribe audio binary data to text.

  The `audio_data` is the raw binary audio content (WAV, M4A, etc.).
  Options may include provider-specific settings such as:

    * `:format` - the audio format (e.g., "wav", "m4a"). Defaults to "wav".
    * `:model` - the Whisper model size (e.g., "tiny", "base", "small").
    * `:language` - optional language hint for transcription.

  Returns `{:ok, text}` on success or `{:error, reason}` on failure.
  """
  @callback transcribe(audio_data :: binary(), opts :: keyword()) ::
              {:ok, String.t()} | {:error, term()}
end
