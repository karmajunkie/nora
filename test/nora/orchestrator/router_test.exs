defmodule Nora.Orchestrator.RouterTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Calendar
  alias Nora.Orchestrator.{Intent, Router}

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()
    %{user: user}
  end

  describe "route/2" do
    test "routes calendar create intent to Calendar Agent", %{user: user} do
      # Set up OAuth token for user
      {:ok, _token} =
        Nora.Accounts.store_oauth_token(user.id, :google, %{
          access_token: "test_token",
          refresh_token: "test_refresh",
          expires_at: DateTime.add(DateTime.utc_now(), 3600) |> DateTime.truncate(:second)
        })

      # Mock SMS for approval
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM123"}} end)

      intent = %Intent{
        domain: :calendar,
        action: :create,
        entities: %{
          "title" => "Dentist appointment",
          "start_time" => "2026-03-10T14:00:00Z",
          "end_time" => "2026-03-10T15:00:00Z",
          "location" => "Dr. Smith's office"
        },
        confidence: 0.95
      }

      {:ok, result} = Router.route(intent, user.id)

      assert result.approval_pending == true
      assert result.text =~ "approval"
    end

    test "routes task create intent to Task Agent", %{user: user} do
      # Mock LLM for task classification
      Nora.LLM.MockProvider
      |> expect(:chat, fn _text, _opts -> {:ok, "personal"} end)

      # Mock SMS for approval
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM456"}} end)

      intent = %Intent{
        domain: :tasks,
        action: :create,
        entities: %{
          "title" => "Buy groceries",
          "priority" => 3
        },
        confidence: 0.9
      }

      {:ok, result} = Router.route(intent, user.id)

      assert result.approval_pending == true
      assert result.text =~ "approval"
    end

    test "routes calendar query intent to Calendar Agent", %{user: user} do
      # Create some test events
      now = DateTime.utc_now() |> DateTime.truncate(:second)
      later = DateTime.add(now, 3600) |> DateTime.truncate(:second)

      Calendar.create_event(%{
        user_id: user.id,
        title: "Test Meeting",
        start_time: now,
        end_time: later
      })

      intent = %Intent{
        domain: :calendar,
        action: :query,
        entities: %{
          "start_time" => DateTime.to_iso8601(DateTime.add(now, -86_400)),
          "end_time" => DateTime.to_iso8601(DateTime.add(now, 86_400))
        },
        confidence: 0.9
      }

      {:ok, result} = Router.route(intent, user.id)

      assert result.approval_pending == false
      assert result.text =~ "Test Meeting"
    end

    test "routes task list intent to Task Agent", %{user: user} do
      intent = %Intent{
        domain: :tasks,
        action: :list,
        entities: %{},
        confidence: 0.9
      }

      {:ok, result} = Router.route(intent, user.id)

      assert result.approval_pending == false
      # Should return a response even if empty
      assert is_binary(result.text)
    end

    test "routes task delegation with target_user", %{user: user} do
      partner = user_fixture()

      # Create a task to delegate
      {:ok, task} =
        Nora.Tasks.create_task(%{
          user_id: user.id,
          title: "Pick up Jake",
          source: :todoist,
          status: :pending,
          priority: 2
        })

      # Mock SMS for approval to partner
      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "SM789"}} end)

      intent = %Intent{
        domain: :tasks,
        action: :create,
        entities: %{
          "title" => "Pick up Jake",
          "task_id" => task.id
        },
        confidence: 0.9,
        target_user: partner.id
      }

      {:ok, result} = Router.route(intent, user.id)

      assert result.approval_pending == true
      assert result.text =~ "partner" or result.text =~ "delegat"
    end

    test "returns :not_routable for unknown/general domains" do
      intent = %Intent{
        domain: :general,
        action: :chat,
        entities: %{},
        confidence: 0.9
      }

      assert {:error, :not_routable} = Router.route(intent, 1)
    end

    test "returns :not_routable for unknown domain" do
      intent = %Intent{
        domain: :unknown,
        action: :unknown,
        entities: %{},
        confidence: 0.3
      }

      assert {:error, :not_routable} = Router.route(intent, 1)
    end

    test "handles agent being down gracefully" do
      intent = %Intent{
        domain: :calendar,
        action: :create,
        entities: %{"title" => "Test"},
        confidence: 0.9
      }

      # Unregister the Calendar Agent name to simulate it being unavailable
      calendar_pid = Process.whereis(Nora.Calendar.Agent)
      Process.unregister(Nora.Calendar.Agent)

      {:ok, result} = Router.route(intent, 1)

      assert result.text =~ "trouble" or result.text =~ "unavailable"
      assert result.approval_pending == false

      # Re-register for other tests
      Process.register(calendar_pid, Nora.Calendar.Agent)
    end
  end

  describe "available_agents/0" do
    test "returns registry of available agents" do
      agents = Router.available_agents()

      assert Map.has_key?(agents, :calendar)
      assert Map.has_key?(agents, :tasks)
      assert agents[:calendar] == Nora.Calendar.Agent
      assert agents[:tasks] == Nora.Tasks.Agent
    end
  end
end
