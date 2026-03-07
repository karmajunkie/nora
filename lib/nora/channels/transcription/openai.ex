defmodule Nora.Channels.Transcription.OpenAI do
  @moduledoc """
  OpenAI Whisper API implementation of the transcription provider behaviour.

  Sends audio data to the OpenAI Whisper API for transcription using `Req`.
  Requires an API key configured via `config :nora, :openai_api_key`.
  """

  @behaviour Nora.Channels.TranscriptionProvider

  require Logger

  @whisper_url "https://api.openai.com/v1/audio/transcriptions"

  @doc """
  Transcribe audio data using the OpenAI Whisper API.

  Sends the audio binary as a multipart upload to OpenAI's transcription
  endpoint. The model defaults to `"whisper-1"`.

  ## Options

    * `:format` - audio format extension (default: `"wav"`)
    * `:language` - optional language hint (e.g., `"en"`)
  """
  @impl true
  @spec transcribe(binary(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def transcribe(audio_data, opts \\ []) do
    api_key = Application.get_env(:nora, :openai_api_key)

    if is_nil(api_key) or api_key == "" do
      {:error, :missing_api_key}
    else
      format = Keyword.get(opts, :format, "wav")
      filename = "audio.#{format}"

      multipart =
        [
          {:file, audio_data, {"form-data", [{"name", "file"}, {"filename", filename}]},
           [{"content-type", mime_type(format)}]},
          {"model", "whisper-1"}
        ]
        |> maybe_add_language(opts)

      case Req.post(@whisper_url,
             headers: [{"authorization", "Bearer #{api_key}"}],
             form_multipart: multipart
           ) do
        {:ok, %Req.Response{status: 200, body: %{"text" => text}}} ->
          {:ok, String.trim(text)}

        {:ok, %Req.Response{status: status, body: body}} ->
          Logger.error("OpenAI Whisper API error: status=#{status} body=#{inspect(body)}")
          {:error, {:openai_error, status, body}}

        {:error, reason} ->
          Logger.error("OpenAI Whisper API request failed: #{inspect(reason)}")
          {:error, {:request_failed, reason}}
      end
    end
  end

  defp maybe_add_language(multipart, opts) do
    case Keyword.get(opts, :language) do
      nil -> multipart
      lang -> multipart ++ [{"language", lang}]
    end
  end

  defp mime_type("wav"), do: "audio/wav"
  defp mime_type("m4a"), do: "audio/mp4"
  defp mime_type("mp3"), do: "audio/mpeg"
  defp mime_type("webm"), do: "audio/webm"
  defp mime_type(_other), do: "application/octet-stream"
end
