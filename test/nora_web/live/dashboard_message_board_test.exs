defmodule NoraWeb.DashboardMessageBoardTest do
  use NoraWeb.ConnCase

  import Mox
  import Nora.AccountsFixtures
  import Phoenix.LiveViewTest

  alias Nora.Home
  alias Nora.Orchestrator.Orchestrator

  setup :verify_on_exit!

  setup %{conn: conn} do
    user = user_fixture()
    conn = log_in_user(conn, user)

    ets_table = :"msg_board_test_#{System.unique_integer([:positive])}"
    name = :"msg_board_orch_#{ets_table}"
    pid = start_supervised!({Orchestrator, name: name, ets_table: ets_table})
    Mox.allow(Nora.LLM.MockProvider, self(), pid)

    %{conn: conn, user: user}
  end

  describe "message board on today tab" do
    test "shows message board form", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=today")
      assert has_element?(view, "#home-message-board")
      assert has_element?(view, "#home-message-form")
    end

    test "can post a message to the home display", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=today")

      view
      |> form("#home-message-form", message: %{content: "Don't forget the milk!"})
      |> render_submit()

      assert render(view) =~ "Don&#39;t forget the milk!"

      messages = Home.list_active_messages()
      assert length(messages) == 1
      assert hd(messages).content == "Don't forget the milk!"
    end

    test "posted message appears on home display", %{conn: conn} do
      {:ok, _dash_view, _html} = live(conn, ~p"/dashboard?tab=today")

      {:ok, home_view, _html} = live(build_conn(), ~p"/dashboard/home")

      # Post from dashboard
      {:ok, _msg} =
        Home.create_message(%{
          content: "Cross-display message",
          posted_at: DateTime.utc_now()
        })

      assert render(home_view) =~ "Cross-display message"
    end

    test "shows existing messages", %{conn: conn, user: user} do
      {:ok, _msg} =
        Home.create_message(%{
          user_id: user.id,
          content: "Existing note",
          posted_at: DateTime.utc_now()
        })

      {:ok, view, _html} = live(conn, ~p"/dashboard?tab=today")
      assert render(view) =~ "Existing note"
    end
  end
end
