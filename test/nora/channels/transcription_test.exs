defmodule Nora.Channels.TranscriptionTest do
  use ExUnit.Case, async: true

  import Mox

  alias Nora.Channels.MockTranscription
  alias Nora.Channels.Transcription

  setup :verify_on_exit!

  describe "transcribe/2" do
    test "delegates to the configured provider" do
      audio_data = "fake audio binary data"

      MockTranscription
      |> expect(:transcribe, fn ^audio_data, [] -> {:ok, "Hello world"} end)

      assert {:ok, "Hello world"} =
               Transcription.transcribe(audio_data)
    end

    test "passes options through to the provider" do
      audio_data = "fake audio"
      opts = [format: "m4a", language: "en"]

      MockTranscription
      |> expect(:transcribe, fn ^audio_data, ^opts -> {:ok, "Transcribed text"} end)

      assert {:ok, "Transcribed text"} =
               Transcription.transcribe(audio_data, opts)
    end

    test "returns error when provider fails and no fallback is configured" do
      audio_data = "bad audio"

      MockTranscription
      |> expect(:transcribe, fn ^audio_data, [] -> {:error, :invalid_audio} end)

      assert {:error, :invalid_audio} =
               Transcription.transcribe(audio_data)
    end

    test "tries fallback provider when primary fails" do
      audio_data = "audio data"

      # Configure a fallback provider for this test
      Application.put_env(
        :nora,
        :transcription_fallback_provider,
        MockTranscription
      )

      on_exit(fn -> Application.delete_env(:nora, :transcription_fallback_provider) end)

      # The primary provider is also MockTranscription in test,
      # so we set up two expectations: first fails, second succeeds
      MockTranscription
      |> expect(:transcribe, fn ^audio_data, [] -> {:error, :primary_failed} end)
      |> expect(:transcribe, fn ^audio_data, [] -> {:ok, "Fallback result"} end)

      assert {:ok, "Fallback result"} =
               Transcription.transcribe(audio_data)
    end
  end
end
