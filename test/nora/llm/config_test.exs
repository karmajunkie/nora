defmodule Nora.LLM.ConfigTest do
  use ExUnit.Case, async: true

  alias Nora.Config

  describe "LLM config helpers" do
    test "llm_provider/0 returns the configured provider" do
      assert Config.llm_provider() == Nora.LLM.MockProvider
    end

    test "llm_model/0 returns the configured model or default" do
      assert is_binary(Config.llm_model()) or is_nil(Config.llm_model())
    end

    test "llm_triage_provider/0 falls back to the main provider" do
      provider = Config.llm_triage_provider()
      assert provider == Config.llm_provider()
    end

    test "llm_triage_model/0 returns a value" do
      assert is_binary(Config.llm_triage_model()) or is_nil(Config.llm_triage_model())
    end
  end
end
