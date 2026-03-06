defmodule NoraWeb.DashboardLiveTest do
  use NoraWeb.ConnCase

  import Nora.AccountsFixtures

  describe "GET /dashboard" do
    test "redirects to login when not authenticated", %{conn: conn} do
      conn = get(conn, ~p"/dashboard")
      assert redirected_to(conn) == ~p"/users/log-in"
    end

    test "renders dashboard when authenticated", %{conn: conn} do
      user = user_fixture()
      conn = conn |> log_in_user(user) |> get(~p"/dashboard")
      assert html_response(conn, 200) =~ "Dashboard"
      assert html_response(conn, 200) =~ user.email
    end
  end
end
