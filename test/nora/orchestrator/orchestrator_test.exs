defmodule Nora.Orchestrator.OrchestratorTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Orchestrator.{Intent, Orchestrator, Response}

  setup :verify_on_exit!

  setup do
    # Start a fresh Orchestrator for each test
    ets_table = :"orchestrator_test_#{System.unique_integer([:positive])}"
    pid = start_supervised!({Orchestrator, name: :"orch_#{ets_table}", ets_table: ets_table})

    # Allow the GenServer process to use Mox expectations from this test process
    Mox.allow(Nora.LLM.MockProvider, self(), pid)

    user = user_fixture()
    %{orchestrator: pid, user: user, ets_table: ets_table}
  end

  describe "start_link/1" do
    test "starts as a named GenServer" do
      ets_table = :"orch_start_test_#{System.unique_integer([:positive])}"

      pid =
        start_supervised!(
          {Orchestrator, name: :orch_start_test, ets_table: ets_table},
          id: :orch_start_test
        )

      assert Process.alive?(pid)
    end
  end

  describe "process_message/4" do
    test "returns a response with parsed intent", %{orchestrator: pid, user: user} do
      intent = %Intent{
        domain: :calendar,
        action: :create,
        entities: %{title: "Dentist"},
        confidence: 0.95,
        raw_text: "Schedule a dentist appointment"
      }

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)
      |> expect(:chat, fn _text, _opts ->
        {:ok, "I'll help you schedule a dentist appointment."}
      end)

      assert {:ok, %Response{} = response} =
               Orchestrator.process_message(pid, user.id, "Schedule a dentist appointment", :web)

      assert response.text == "I'll help you schedule a dentist appointment."
      assert response.intent.domain == :calendar
      assert response.intent.confidence == 0.95
    end

    test "maintains conversation context across messages", %{orchestrator: pid, user: user} do
      intent1 = %Intent{
        domain: :calendar,
        action: :create,
        confidence: 0.9,
        raw_text: "Schedule a meeting"
      }

      intent2 = %Intent{
        domain: :calendar,
        action: :create,
        confidence: 0.9,
        raw_text: "Make it at 3pm"
      }

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn "Schedule a meeting", _opts -> {:ok, intent1} end)
      |> expect(:chat, fn _text, opts ->
        # First call should have no prior context
        context = Keyword.get(opts, :context, [])
        assert context == []
        {:ok, "I'll schedule a meeting. What time?"}
      end)
      |> expect(:parse_intent, fn "Make it at 3pm", _opts -> {:ok, intent2} end)
      |> expect(:chat, fn _text, opts ->
        # Second call should have prior context
        context = Keyword.get(opts, :context, [])
        assert length(context) == 2
        {:ok, "Got it, scheduling for 3pm."}
      end)

      {:ok, _} = Orchestrator.process_message(pid, user.id, "Schedule a meeting", :web)
      {:ok, response2} = Orchestrator.process_message(pid, user.id, "Make it at 3pm", :web)

      assert response2.text == "Got it, scheduling for 3pm."
    end

    test "low-confidence intents trigger clarification", %{orchestrator: pid, user: user} do
      low_confidence_intent = %Intent{
        domain: :unknown,
        action: :unknown,
        confidence: 0.3,
        context_needed: true,
        raw_text: "hmm"
      }

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, low_confidence_intent} end)
      |> expect(:chat, fn _text, opts ->
        system_prompt = Keyword.get(opts, :system_prompt, "")
        assert system_prompt =~ "clarif"
        {:ok, "Could you tell me more about what you'd like to do?"}
      end)

      {:ok, response} = Orchestrator.process_message(pid, user.id, "hmm", :web)

      assert response.text =~ "Could you tell me more"
      assert response.intent.confidence == 0.3
    end

    test "LLM errors result in friendly fallback messages", %{orchestrator: pid, user: user} do
      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:error, :api_error} end)

      {:ok, response} = Orchestrator.process_message(pid, user.id, "Hello", :web)

      assert response.text =~ "trouble"
      assert response.intent == nil
    end

    test "different users have independent contexts", %{orchestrator: pid, user: user} do
      user2 = user_fixture()

      intent = %Intent{domain: :general, action: :chat, confidence: 0.9, raw_text: "Hi"}

      Nora.LLM.MockProvider
      |> expect(:parse_intent, 2, fn _text, _opts -> {:ok, intent} end)
      |> expect(:chat, fn _text, opts ->
        assert Keyword.get(opts, :context, []) == []
        {:ok, "Hello user 1!"}
      end)
      |> expect(:chat, fn _text, opts ->
        # User 2 should also have empty context (independent)
        assert Keyword.get(opts, :context, []) == []
        {:ok, "Hello user 2!"}
      end)

      {:ok, r1} = Orchestrator.process_message(pid, user.id, "Hi", :web)
      {:ok, r2} = Orchestrator.process_message(pid, user2.id, "Hi", :web)

      assert r1.text == "Hello user 1!"
      assert r2.text == "Hello user 2!"
    end

    test "chat error falls back gracefully", %{orchestrator: pid, user: user} do
      intent = %Intent{domain: :general, action: :chat, confidence: 0.9, raw_text: "Hi"}

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)
      |> expect(:chat, fn _text, _opts -> {:error, :timeout} end)

      {:ok, response} = Orchestrator.process_message(pid, user.id, "Hi", :web)

      assert response.text =~ "trouble"
    end
  end

  describe "conversation context" do
    test "context is limited to max messages", %{orchestrator: pid, user: user} do
      intent = %Intent{domain: :general, action: :chat, confidence: 0.9, raw_text: "msg"}

      # Send 15 messages to exceed the default context limit (10 pairs = 20 entries)
      for i <- 1..15 do
        Nora.LLM.MockProvider
        |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)
        |> expect(:chat, fn _text, opts ->
          context = Keyword.get(opts, :context, [])
          # Context should never exceed the max (20 entries = 10 user + 10 assistant)
          assert length(context) <= 20
          {:ok, "Response #{i}"}
        end)

        {:ok, _} = Orchestrator.process_message(pid, user.id, "Message #{i}", :web)
      end
    end
  end
end
