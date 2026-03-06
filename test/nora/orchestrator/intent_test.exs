defmodule Nora.Orchestrator.IntentTest do
  use ExUnit.Case, async: true

  alias Nora.Orchestrator.Intent

  describe "new/1" do
    test "creates an intent with all fields" do
      intent =
        Intent.new(%{
          domain: :calendar,
          action: :create,
          entities: %{title: "Dentist", date: "tomorrow"},
          confidence: 0.95,
          target_user: 1,
          context_needed: false,
          raw_text: "Schedule dentist tomorrow"
        })

      assert %Intent{} = intent
      assert intent.domain == :calendar
      assert intent.action == :create
      assert intent.entities == %{title: "Dentist", date: "tomorrow"}
      assert intent.confidence == 0.95
      assert intent.target_user == 1
      assert intent.context_needed == false
      assert intent.raw_text == "Schedule dentist tomorrow"
    end

    test "uses defaults for optional fields" do
      intent = Intent.new(%{raw_text: "hello"})

      assert intent.domain == :unknown
      assert intent.action == :unknown
      assert intent.entities == %{}
      assert intent.confidence == 0.0
      assert intent.target_user == nil
      assert intent.context_needed == false
      assert intent.raw_text == "hello"
    end
  end

  describe "struct defaults" do
    test "has correct default values" do
      intent = %Intent{}

      assert intent.domain == :unknown
      assert intent.action == :unknown
      assert intent.entities == %{}
      assert intent.confidence == 0.0
      assert intent.target_user == nil
      assert intent.context_needed == false
      assert intent.raw_text == nil
    end
  end
end
