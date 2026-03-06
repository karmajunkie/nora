defmodule Nora.Orchestrator.OrchestratorRoutingTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Orchestrator.{Intent, Orchestrator, Response}

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    ets_table = :"orchestrator_routing_test_#{System.unique_integer([:positive])}"
    pid = start_supervised!({Orchestrator, name: :"orch_#{ets_table}", ets_table: ets_table})

    user = user_fixture()
    %{orchestrator: pid, user: user}
  end

  describe "routing calendar intents" do
    test "schedule a meeting routes to Calendar Agent and creates approval", %{
      orchestrator: pid,
      user: user
    } do
      # Set up OAuth token
      {:ok, _token} =
        Nora.Accounts.store_oauth_token(user.id, :google, %{
          access_token: "test_token",
          refresh_token: "test_refresh",
          expires_at: DateTime.add(DateTime.utc_now(), 3600) |> DateTime.truncate(:second)
        })

      intent = %Intent{
        domain: :calendar,
        action: :create,
        entities: %{
          "title" => "Meeting with Sarah",
          "start_time" => "2026-03-10T14:00:00Z",
          "end_time" => "2026-03-10T15:00:00Z"
        },
        confidence: 0.95,
        raw_text: "Schedule a meeting tomorrow at 2pm"
      }

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM123"}} end)

      {:ok, %Response{} = response} =
        Orchestrator.process_message(pid, user.id, "Schedule a meeting tomorrow at 2pm", :sms)

      assert response.approval_pending == true
      assert response.intent.domain == :calendar
      assert response.text =~ "approval"
    end
  end

  describe "routing task intents" do
    test "add todo routes to Task Agent and creates approval", %{
      orchestrator: pid,
      user: user
    } do
      intent = %Intent{
        domain: :tasks,
        action: :create,
        entities: %{
          "title" => "Buy groceries"
        },
        confidence: 0.9,
        raw_text: "Add buy groceries to my todo list"
      }

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)
      # Task classification LLM call
      |> expect(:chat, fn _text, _opts -> {:ok, "personal"} end)

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM456"}} end)

      {:ok, %Response{} = response} =
        Orchestrator.process_message(pid, user.id, "Add buy groceries to my todo list", :sms)

      assert response.approval_pending == true
      assert response.intent.domain == :tasks
      assert response.text =~ "approval"
    end
  end

  describe "routing delegation intents" do
    test "ask partner to pick up Jake routes to Task Agent with delegation", %{
      orchestrator: pid,
      user: user
    } do
      partner = user_fixture()

      # Create a task that can be delegated
      {:ok, task} =
        Nora.Tasks.create_task(%{
          user_id: user.id,
          title: "Pick up Jake",
          source: :todoist,
          status: :pending,
          priority: 2
        })

      intent = %Intent{
        domain: :tasks,
        action: :create,
        entities: %{
          "title" => "Pick up Jake",
          "task_id" => task.id
        },
        confidence: 0.9,
        target_user: partner.id,
        raw_text: "Ask partner to pick up Jake"
      }

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)

      # SMS to partner for delegation approval
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM789"}} end)

      {:ok, %Response{} = response} =
        Orchestrator.process_message(pid, user.id, "Ask partner to pick up Jake", :sms)

      assert response.approval_pending == true
      assert response.text =~ "delegat" or response.text =~ "partner"
    end
  end

  describe "multi-step flows" do
    test "maintains context across messages for multi-step calendar creation", %{
      orchestrator: pid,
      user: user
    } do
      # First message: user wants to schedule but no time given
      intent1 = %Intent{
        domain: :calendar,
        action: :create,
        entities: %{"title" => "Meeting with Sarah"},
        confidence: 0.7,
        context_needed: true,
        raw_text: "Schedule a meeting with Sarah"
      }

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent1} end)
      |> expect(:chat, fn _text, _opts ->
        {:ok, "I'd be happy to schedule a meeting with Sarah. What time works best?"}
      end)

      {:ok, response1} =
        Orchestrator.process_message(pid, user.id, "Schedule a meeting with Sarah", :sms)

      # First response should ask for more info (not route yet because context_needed)
      assert response1.text =~ "time"
      assert response1.approval_pending == false

      # Second message: user provides the time
      {:ok, _token} =
        Nora.Accounts.store_oauth_token(user.id, :google, %{
          access_token: "test_token",
          refresh_token: "test_refresh",
          expires_at: DateTime.add(DateTime.utc_now(), 3600) |> DateTime.truncate(:second)
        })

      intent2 = %Intent{
        domain: :calendar,
        action: :create,
        entities: %{
          "title" => "Meeting with Sarah",
          "start_time" => "2026-03-10T14:00:00Z",
          "end_time" => "2026-03-10T15:00:00Z"
        },
        confidence: 0.95,
        context_needed: false,
        raw_text: "Make it at 2pm tomorrow"
      }

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent2} end)

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM101"}} end)

      {:ok, response2} =
        Orchestrator.process_message(pid, user.id, "Make it at 2pm tomorrow", :sms)

      # Second response should now route to agent and create approval
      assert response2.approval_pending == true
      assert response2.intent.domain == :calendar
    end
  end

  describe "agent failure handling" do
    test "agent being down produces friendly error message", %{
      orchestrator: pid,
      user: user
    } do
      intent = %Intent{
        domain: :calendar,
        action: :create,
        entities: %{"title" => "Test"},
        confidence: 0.95,
        raw_text: "Schedule something"
      }

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)

      # Unregister the Calendar Agent name to simulate it being truly unavailable
      calendar_pid = Process.whereis(Nora.Calendar.Agent)
      Process.unregister(Nora.Calendar.Agent)

      {:ok, %Response{} = response} =
        Orchestrator.process_message(pid, user.id, "Schedule something", :sms)

      assert response.text =~ "trouble" or response.text =~ "unavailable"
      assert response.approval_pending == false

      # Re-register for other tests
      Process.register(calendar_pid, Nora.Calendar.Agent)
    end
  end

  describe "general/unknown intents still use LLM chat" do
    test "general chat intents are handled conversationally", %{
      orchestrator: pid,
      user: user
    } do
      intent = %Intent{
        domain: :general,
        action: :chat,
        entities: %{},
        confidence: 0.9,
        raw_text: "Hello!"
      }

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)
      |> expect(:chat, fn _text, _opts -> {:ok, "Hello! How can I help you today?"} end)

      {:ok, %Response{} = response} =
        Orchestrator.process_message(pid, user.id, "Hello!", :sms)

      assert response.text == "Hello! How can I help you today?"
      assert response.approval_pending == false
    end
  end
end
