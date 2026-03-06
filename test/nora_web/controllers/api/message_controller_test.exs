defmodule NoraWeb.API.MessageControllerTest do
  use NoraWeb.ConnCase

  import Mox

  alias Nora.AccountsFixtures
  alias Nora.Conversations
  alias Nora.Orchestrator.Intent

  setup :verify_on_exit!

  setup do
    user = AccountsFixtures.user_fixture()
    {:ok, token, user} = Nora.Accounts.generate_api_token(user)

    # Allow the globally supervised Orchestrator to use Mox expectations
    orchestrator_pid = GenServer.whereis(Nora.Orchestrator.Orchestrator)
    Mox.allow(Nora.LLM.MockProvider, self(), orchestrator_pid)

    %{user: user, token: token}
  end

  describe "POST /api/messages" do
    test "returns 200 with response for valid request", %{conn: conn, token: token} do
      intent = %Intent{domain: :calendar, action: :query, confidence: 0.9}

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)
      |> expect(:chat, fn _text, _opts -> {:ok, "Here's your schedule."} end)

      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> put_req_header("content-type", "application/json")
        |> post("/api/messages", %{"text" => "What's on my calendar?"})

      assert %{"response" => "Here's your schedule.", "intent" => intent_json} =
               json_response(conn, 200)

      assert intent_json["domain"] == "calendar"
      assert intent_json["action"] == "query"
    end

    test "returns 401 for invalid token", %{conn: conn} do
      conn =
        conn
        |> put_req_header("authorization", "Bearer invalid-token")
        |> put_req_header("content-type", "application/json")
        |> post("/api/messages", %{"text" => "Hello"})

      assert json_response(conn, 401)["error"] == "invalid_token"
    end

    test "returns 401 for missing token", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/messages", %{"text" => "Hello"})

      assert json_response(conn, 401)["error"] == "missing_token"
    end

    test "returns 422 for missing text field", %{conn: conn, token: token} do
      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> put_req_header("content-type", "application/json")
        |> post("/api/messages", %{})

      assert json_response(conn, 422)["error"] == "missing_text"
    end

    test "persists inbound and outbound conversations", %{conn: conn, user: user, token: token} do
      intent = %Intent{domain: :general, action: :chat, confidence: 0.8}

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)
      |> expect(:chat, fn _text, _opts -> {:ok, "Hi there!"} end)

      conn
      |> put_req_header("authorization", "Bearer #{token}")
      |> put_req_header("content-type", "application/json")
      |> post("/api/messages", %{"text" => "Hello"})

      conversations = Conversations.list_conversations_for_user(user.id)
      assert length(conversations) == 2

      inbound = Enum.find(conversations, &(&1.direction == :inbound))
      outbound = Enum.find(conversations, &(&1.direction == :outbound))

      assert inbound.content == "Hello"
      assert inbound.channel == :api
      assert outbound.content == "Hi there!"
      assert outbound.channel == :api
    end

    test "returns 429 when rate limited", %{conn: conn, token: token} do
      intent = %Intent{domain: :general, action: :chat, confidence: 0.8}

      Nora.LLM.MockProvider
      |> stub(:parse_intent, fn _text, _opts -> {:ok, intent} end)
      |> stub(:chat, fn _text, _opts -> {:ok, "Response"} end)

      results =
        for _i <- 1..31 do
          conn
          |> put_req_header("authorization", "Bearer #{token}")
          |> put_req_header("content-type", "application/json")
          |> post("/api/messages", %{"text" => "Hello"})
          |> Map.get(:status)
        end

      assert 429 in results
    end
  end
end
