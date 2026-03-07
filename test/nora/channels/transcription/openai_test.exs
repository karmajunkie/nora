defmodule Nora.Channels.Transcription.OpenAITest do
  use ExUnit.Case, async: true

  alias Nora.Channels.Transcription.OpenAI

  describe "transcribe/2" do
    test "returns error when API key is missing" do
      original = Application.get_env(:nora, :openai_api_key)
      Application.put_env(:nora, :openai_api_key, nil)
      on_exit(fn -> Application.put_env(:nora, :openai_api_key, original) end)

      assert {:error, :missing_api_key} = OpenAI.transcribe("audio data")
    end

    test "returns error when API key is empty string" do
      original = Application.get_env(:nora, :openai_api_key)
      Application.put_env(:nora, :openai_api_key, "")
      on_exit(fn -> Application.put_env(:nora, :openai_api_key, original) end)

      assert {:error, :missing_api_key} = OpenAI.transcribe("audio data")
    end
  end
end
