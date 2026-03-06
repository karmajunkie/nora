defmodule NoraWeb.OAuthControllerTest do
  use NoraWeb.ConnCase

  import Mox

  setup :verify_on_exit!
  setup :register_and_log_in_user

  describe "GET /oauth/:provider/authorize" do
    test "redirects to Google OAuth consent screen", %{conn: conn} do
      conn = get(conn, ~p"/oauth/google/authorize")
      assert redirected_to(conn) =~ "https://accounts.google.com/o/oauth2/v2/auth"
      location = redirected_to(conn)
      assert location =~ "scope="
      assert location =~ "calendar"
      assert location =~ "gmail.readonly"
      assert location =~ "response_type=code"
    end

    test "returns 404 for unsupported provider", %{conn: conn} do
      conn = get(conn, ~p"/oauth/unsupported/authorize")
      assert conn.status == 404
    end
  end

  describe "GET /oauth/:provider/callback" do
    test "exchanges code for tokens and stores them", %{conn: conn, user: user} do
      Nora.Accounts.MockOAuthHTTP
      |> expect(:exchange_code, fn :google, "test_code", _redirect_uri ->
        {:ok,
         %{
           access_token: "google_access_token",
           refresh_token: "google_refresh_token",
           expires_in: 3600,
           token_type: "Bearer",
           scope:
             "https://www.googleapis.com/auth/calendar https://www.googleapis.com/auth/gmail.readonly"
         }}
      end)

      conn = get(conn, ~p"/oauth/google/callback", %{"code" => "test_code"})

      assert redirected_to(conn) =~ "/users/settings"
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "connected"

      # Verify token was stored
      assert {:ok, token} = Nora.Accounts.get_oauth_token(user.id, :google)
      assert token.access_token == "google_access_token"
      assert token.refresh_token == "google_refresh_token"
    end

    test "handles error from OAuth provider", %{conn: conn} do
      conn =
        get(conn, ~p"/oauth/google/callback", %{
          "error" => "access_denied",
          "error_description" => "User denied access"
        })

      assert redirected_to(conn) =~ "/users/settings"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "denied"
    end

    test "handles failed token exchange", %{conn: conn} do
      Nora.Accounts.MockOAuthHTTP
      |> expect(:exchange_code, fn :google, "bad_code", _redirect_uri ->
        {:error, :exchange_failed}
      end)

      conn = get(conn, ~p"/oauth/google/callback", %{"code" => "bad_code"})

      assert redirected_to(conn) =~ "/users/settings"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "Failed"
    end
  end
end
