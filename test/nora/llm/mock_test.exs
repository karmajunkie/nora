defmodule Nora.LLM.MockTest do
  use ExUnit.Case, async: true

  alias Nora.LLM.Mock
  alias Nora.Orchestrator.Intent

  describe "chat/2" do
    test "returns a default conversational response" do
      assert {:ok, response} = Mock.chat("Hello!", [])
      assert is_binary(response)
    end

    test "returns a configurable response when response option is given" do
      assert {:ok, "Custom reply"} = Mock.chat("Hello!", response: "Custom reply")
    end
  end

  describe "parse_intent/2" do
    test "returns a default intent" do
      assert {:ok, %Intent{} = intent} = Mock.parse_intent("Schedule dentist", [])
      assert intent.domain == :general
      assert intent.action == :chat
      assert intent.raw_text == "Schedule dentist"
    end

    test "returns a configurable intent when intent option is given" do
      custom_intent = Intent.new(%{domain: :calendar, action: :create, confidence: 0.95})

      assert {:ok, ^custom_intent} = Mock.parse_intent("Schedule dentist", intent: custom_intent)
    end

    test "returns an error when error option is given" do
      assert {:error, :api_error} = Mock.parse_intent("test", error: :api_error)
    end
  end
end
