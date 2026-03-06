defmodule Nora.Orchestrator.ResponseTest do
  use ExUnit.Case, async: true

  alias Nora.Orchestrator.Intent
  alias Nora.Orchestrator.Response

  describe "new/1" do
    test "creates a response with all fields" do
      intent = Intent.new(%{domain: :calendar, action: :create, confidence: 0.9})

      response =
        Response.new(%{
          text: "I'll schedule that for you.",
          intent: intent,
          approval_pending: true,
          suggested_actions: ["confirm", "cancel"]
        })

      assert %Response{} = response
      assert response.text == "I'll schedule that for you."
      assert response.intent == intent
      assert response.approval_pending == true
      assert response.suggested_actions == ["confirm", "cancel"]
    end

    test "uses defaults for optional fields" do
      response = Response.new(%{text: "Hello!"})

      assert response.text == "Hello!"
      assert response.intent == nil
      assert response.approval_pending == false
      assert response.suggested_actions == []
    end
  end

  describe "struct defaults" do
    test "has correct default values" do
      response = %Response{}

      assert response.text == nil
      assert response.intent == nil
      assert response.approval_pending == false
      assert response.suggested_actions == []
    end
  end
end
