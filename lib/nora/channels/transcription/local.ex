defmodule Nora.Channels.Transcription.Local do
  @moduledoc """
  Local faster-whisper implementation of the transcription provider behaviour.

  Uses Pythonx to call faster-whisper for on-device transcription.
  Requires the `pythonx` dependency and the `faster-whisper` Python package.

  The model size is configurable via `config :nora, :whisper_model, "base"`.
  Supported sizes: `"tiny"`, `"base"`, `"small"`.
  """

  @behaviour Nora.Channels.TranscriptionProvider

  require Logger

  @doc """
  Transcribe audio data using local faster-whisper via Pythonx.

  Writes the audio data to a temporary file, invokes faster-whisper
  through Pythonx, and returns the transcribed text.

  ## Options

    * `:format` - audio format extension (default: `"wav"`)
    * `:model` - Whisper model size override (default: from config)
  """
  @impl true
  @spec transcribe(binary(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def transcribe(audio_data, opts \\ []) do
    model = Keyword.get(opts, :model, whisper_model())
    format = Keyword.get(opts, :format, "wav")

    with {:ok, tmp_path} <- write_temp_file(audio_data, format),
         {:ok, text} <- run_transcription(tmp_path, model) do
      cleanup_temp_file(tmp_path)
      {:ok, String.trim(text)}
    else
      {:error, reason} = error ->
        Logger.error("Local transcription failed: #{inspect(reason)}")
        error
    end
  end

  defp write_temp_file(audio_data, format) do
    tmp_dir = System.tmp_dir!()
    filename = "nora_whisper_#{System.unique_integer([:positive])}.#{format}"
    path = Path.join(tmp_dir, filename)

    case File.write(path, audio_data) do
      :ok -> {:ok, path}
      {:error, reason} -> {:error, {:temp_file_write, reason}}
    end
  end

  defp run_transcription(audio_path, model) do
    python_code = """
    from faster_whisper import WhisperModel

    model = WhisperModel("#{model}", device="cpu", compute_type="int8")
    segments, _info = model.transcribe("#{audio_path}")
    text = " ".join([segment.text for segment in segments])
    """

    try do
      case Pythonx.eval(python_code, %{}) do
        {:ok, %{"text" => text}} ->
          {:ok, text}

        {:ok, result} ->
          # Pythonx returns the last expression value
          {:ok, to_string(result)}

        {:error, reason} ->
          {:error, {:pythonx_error, reason}}
      end
    rescue
      e ->
        {:error, {:pythonx_error, Exception.message(e)}}
    end
  end

  defp cleanup_temp_file(path) do
    File.rm(path)
  end

  defp whisper_model do
    Application.get_env(:nora, :whisper_model, "base")
  end
end
