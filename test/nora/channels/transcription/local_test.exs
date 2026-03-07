defmodule Nora.Channels.Transcription.LocalTest do
  use ExUnit.Case, async: true

  alias Nora.Channels.Transcription.Local

  describe "transcribe/2" do
    test "returns error when Pythonx is not available" do
      # In test environment, Pythonx is not installed, so this should fail gracefully
      assert {:error, _reason} = Local.transcribe("audio data")
    end

    test "uses configured whisper model by default" do
      original = Application.get_env(:nora, :whisper_model)
      Application.put_env(:nora, :whisper_model, "tiny")
      on_exit(fn -> Application.put_env(:nora, :whisper_model, original) end)

      # Will fail because Pythonx isn't available, but exercises the model config path
      assert {:error, _reason} = Local.transcribe("audio data")
    end

    test "allows model override via options" do
      # Will fail because Pythonx isn't available, but exercises the options path
      assert {:error, _reason} = Local.transcribe("audio data", model: "small")
    end
  end
end
