defmodule NoraWeb.DashboardLiveTest do
  use NoraWeb.ConnCase

  import Mox
  import Nora.AccountsFixtures
  import Phoenix.LiveViewTest

  alias Nora.Conversations
  alias Nora.Orchestrator.{Intent, Orchestrator}

  setup :verify_on_exit!

  describe "unauthenticated access" do
    test "redirects to login", %{conn: conn} do
      assert {:error, redirect} = live(conn, ~p"/dashboard")
      assert {:redirect, %{to: "/users/log-in"}} = redirect
    end
  end

  describe "authenticated dashboard" do
    setup %{conn: conn} do
      user = user_fixture()
      conn = log_in_user(conn, user)

      # Start a test-specific Orchestrator
      ets_table = :"dash_test_#{System.unique_integer([:positive])}"
      name = :"dash_orch_#{ets_table}"
      pid = start_supervised!({Orchestrator, name: name, ets_table: ets_table})
      Mox.allow(Nora.LLM.MockProvider, self(), pid)

      %{conn: conn, user: user, orchestrator: pid, orchestrator_name: name}
    end

    test "renders dashboard with assistant name", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/dashboard")
      assert html =~ Nora.Config.assistant_name()
    end

    test "shows conversation history on chat tab", %{conn: conn, user: user} do
      {:ok, _} =
        Conversations.create_conversation(%{
          user_id: user.id,
          channel: :web,
          direction: :inbound,
          content: "What's for dinner?"
        })

      {:ok, _} =
        Conversations.create_conversation(%{
          user_id: user.id,
          channel: :web,
          direction: :outbound,
          content: "How about tacos?"
        })

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=chat")
      assert has_element?(view, "#conversations")
      assert render(view) =~ "What&#39;s for dinner?"
      assert render(view) =~ "How about tacos?"
    end

    test "does not show other users' conversations on chat tab", %{conn: conn} do
      other_user = user_fixture()

      {:ok, _} =
        Conversations.create_conversation(%{
          user_id: other_user.id,
          channel: :web,
          direction: :inbound,
          content: "Secret message from other user"
        })

      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=chat")
      refute html =~ "Secret message from other user"
    end

    test "sends a message and shows response on chat tab", %{
      conn: conn,
      orchestrator_name: name
    } do
      intent = %Intent{
        domain: :general,
        action: :chat,
        entities: %{},
        confidence: 0.9,
        raw_text: "Hello Nora"
      }

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)
      |> expect(:chat, fn _text, _opts -> {:ok, "Hi there! How can I help?"} end)

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=chat")

      # Override the orchestrator name used by the LiveView
      send(view.pid, {:set_orchestrator, name})

      view
      |> form("#message-form", %{message: "Hello Nora"})
      |> render_submit()

      html = render(view)
      assert html =~ "Hello Nora"
      assert html =~ "Hi there! How can I help?"
    end

    test "persists conversations with web channel", %{
      conn: conn,
      user: user,
      orchestrator_name: name
    } do
      intent = %Intent{
        domain: :general,
        action: :chat,
        entities: %{},
        confidence: 0.9,
        raw_text: "Test message"
      }

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)
      |> expect(:chat, fn _text, _opts -> {:ok, "Got it!"} end)

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=chat")
      send(view.pid, {:set_orchestrator, name})

      view
      |> form("#message-form", %{message: "Test message"})
      |> render_submit()

      conversations = Conversations.list_conversations_for_user(user.id)
      assert length(conversations) == 2

      [inbound, outbound] = conversations
      assert inbound.channel == :web
      assert inbound.direction == :inbound
      assert inbound.content == "Test message"
      assert outbound.channel == :web
      assert outbound.direction == :outbound
      assert outbound.content == "Got it!"
    end

    test "navigation links are present", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard")

      assert has_element?(view, "#nav-today")
      assert has_element?(view, "#nav-chat")
      assert has_element?(view, "#nav-meals")
      assert has_element?(view, "#nav-family")
      assert has_element?(view, "#nav-approvals")
      assert has_element?(view, "#nav-history")
      assert has_element?(view, "#nav-preferences")
    end

    test "empty state message when no conversations on chat tab", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/dashboard?tab=chat")
      assert html =~ "No conversations yet"
    end
  end
end
