defmodule NoraWeb.OAuthController do
  @moduledoc """
  Handles OAuth 2.0 web flows for external service integrations.

  Supports the authorization redirect and callback for Google (and
  future providers like Asana). Tokens are stored encrypted via
  `Nora.Accounts.store_oauth_token/3`.
  """

  use NoraWeb, :controller

  require Logger

  @google_auth_url "https://accounts.google.com/o/oauth2/v2/auth"
  @google_scopes "https://www.googleapis.com/auth/calendar https://www.googleapis.com/auth/gmail.readonly"

  @supported_providers ~w(google)

  # ── Public API ──────────────────────────────────────────────

  @doc "Redirects the user to the OAuth provider's consent screen."
  @spec authorize(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def authorize(conn, %{"provider" => "google"}) do
    params =
      URI.encode_query(%{
        client_id: google_client_id(),
        redirect_uri: oauth_callback_url(conn, :google),
        response_type: "code",
        scope: @google_scopes,
        access_type: "offline",
        prompt: "consent"
      })

    redirect(conn, external: "#{@google_auth_url}?#{params}")
  end

  def authorize(conn, %{"provider" => provider}) when provider not in @supported_providers do
    conn
    |> put_status(:not_found)
    |> text("Unknown OAuth provider")
  end

  @doc "Handles the OAuth callback with authorization code or error."
  @spec callback(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def callback(conn, %{"provider" => "google", "error" => error} = params) do
    description = Map.get(params, "error_description", error)
    Logger.warning("Google OAuth denied: #{description}")

    conn
    |> put_flash(:error, "Google access denied: #{description}")
    |> redirect(to: ~p"/users/settings")
  end

  def callback(conn, %{"provider" => "google", "code" => code}) do
    user = conn.assigns.current_scope.user
    oauth_http = Application.get_env(:nora, :oauth_http, Nora.Accounts.OAuthHTTPClient)
    redirect_uri = oauth_callback_url(conn, :google)

    case oauth_http.exchange_code(:google, code, redirect_uri) do
      {:ok, response} ->
        expires_at =
          DateTime.utc_now()
          |> DateTime.add(response[:expires_in] || 3600, :second)
          |> DateTime.truncate(:second)

        scopes = parse_scopes(response[:scope])

        attrs = %{
          access_token: response.access_token,
          refresh_token: response[:refresh_token],
          token_type: response[:token_type] || "Bearer",
          expires_at: expires_at,
          scopes: scopes
        }

        case Nora.Accounts.store_oauth_token(user.id, :google, attrs) do
          {:ok, _token} ->
            conn
            |> put_flash(:info, "Google account connected successfully.")
            |> redirect(to: ~p"/users/settings")

          {:error, _changeset} ->
            conn
            |> put_flash(:error, "Failed to store OAuth tokens.")
            |> redirect(to: ~p"/users/settings")
        end

      {:error, _reason} ->
        conn
        |> put_flash(:error, "Failed to exchange authorization code.")
        |> redirect(to: ~p"/users/settings")
    end
  end

  # ── Private ─────────────────────────────────────────────────

  defp oauth_callback_url(conn, :google) do
    url(conn, ~p"/oauth/google/callback")
  end

  defp google_client_id do
    Application.get_env(:nora, :google_oauth, [])[:client_id] || ""
  end

  defp parse_scopes(nil), do: []

  defp parse_scopes(scope_string) when is_binary(scope_string) do
    scope_string
    |> String.split(" ", trim: true)
    |> Enum.map(&extract_scope_name/1)
  end

  defp extract_scope_name(scope) do
    case String.split(scope, "/") do
      parts when length(parts) > 1 -> List.last(parts)
      _ -> scope
    end
  end
end
