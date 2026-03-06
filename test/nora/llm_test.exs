defmodule Nora.LLMTest do
  use ExUnit.Case

  import Mox

  alias Nora.Orchestrator.Intent

  setup :verify_on_exit!

  describe "chat/2" do
    test "delegates to the configured provider" do
      Nora.LLM.MockProvider
      |> expect(:chat, fn "Hello!", _opts ->
        {:ok, "Hi there!"}
      end)

      assert {:ok, "Hi there!"} = Nora.LLM.chat("Hello!")
    end

    test "passes options through to the provider" do
      Nora.LLM.MockProvider
      |> expect(:chat, fn "Hello!", opts ->
        assert opts[:model] == "claude-sonnet-4-20250514"
        {:ok, "Response"}
      end)

      assert {:ok, "Response"} = Nora.LLM.chat("Hello!", model: "claude-sonnet-4-20250514")
    end
  end

  describe "parse_intent/2" do
    test "delegates to the configured provider" do
      intent = Intent.new(%{domain: :calendar, action: :create, confidence: 0.9})

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn "Schedule dentist", _opts ->
        {:ok, intent}
      end)

      assert {:ok, ^intent} = Nora.LLM.parse_intent("Schedule dentist")
    end

    test "passes options through to the provider" do
      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn "test", opts ->
        assert opts[:user_id] == 42
        {:ok, Intent.new(%{raw_text: "test"})}
      end)

      assert {:ok, %Intent{}} = Nora.LLM.parse_intent("test", user_id: 42)
    end
  end

  describe "provider can be swapped via config" do
    test "reads provider from application config" do
      assert Application.get_env(:nora, :llm_provider) == Nora.LLM.MockProvider
    end
  end
end
