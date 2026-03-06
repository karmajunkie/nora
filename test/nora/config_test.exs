defmodule Nora.ConfigTest do
  use ExUnit.Case, async: true

  describe "assistant_name/0" do
    test "returns the configured assistant name" do
      assert Nora.Config.assistant_name() == "Nora"
    end
  end

  describe "personality/0" do
    test "returns the configured personality map" do
      personality = Nora.Config.personality()

      assert %{
               tone: :warm,
               humor: :light,
               verbosity: :concise,
               emoji_usage: :moderate,
               system_prompt: "You are Nora, a warm and efficient family assistant."
             } = personality
    end
  end
end
