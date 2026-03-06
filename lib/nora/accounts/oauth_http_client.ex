defmodule Nora.Accounts.OAuthHTTPClient do
  @moduledoc """
  Production implementation of `Nora.Accounts.OAuthHTTP`.

  Uses `Req` to exchange authorization codes and refresh tokens
  with OAuth providers (Google, Asana).
  """

  @behaviour Nora.Accounts.OAuthHTTP

  require Logger

  # ── Public API ──────────────────────────────────────────────

  @impl true
  @spec exchange_code(Nora.Accounts.OAuthHTTP.provider(), String.t(), String.t()) ::
          {:ok, Nora.Accounts.OAuthHTTP.token_response()} | {:error, term()}
  def exchange_code(:google, code, redirect_uri) do
    body = %{
      code: code,
      client_id: google_client_id(),
      client_secret: google_client_secret(),
      redirect_uri: redirect_uri,
      grant_type: "authorization_code"
    }

    post_token_request("https://oauth2.googleapis.com/token", body)
  end

  def exchange_code(provider, _code, _redirect_uri) do
    {:error, {:unsupported_provider, provider}}
  end

  @impl true
  @spec refresh_token(Nora.Accounts.OAuthHTTP.provider(), String.t()) ::
          {:ok, Nora.Accounts.OAuthHTTP.token_response()} | {:error, term()}
  def refresh_token(:google, refresh_token_value) do
    body = %{
      refresh_token: refresh_token_value,
      client_id: google_client_id(),
      client_secret: google_client_secret(),
      grant_type: "refresh_token"
    }

    post_token_request("https://oauth2.googleapis.com/token", body)
  end

  def refresh_token(provider, _refresh_token) do
    {:error, {:unsupported_provider, provider}}
  end

  # ── Private ─────────────────────────────────────────────────

  defp post_token_request(url, body) do
    case Req.post(url, form: body) do
      {:ok, %Req.Response{status: 200, body: resp_body}} ->
        {:ok,
         %{
           access_token: resp_body["access_token"],
           refresh_token: resp_body["refresh_token"],
           expires_in: resp_body["expires_in"],
           token_type: resp_body["token_type"] || "Bearer"
         }}

      {:ok, %Req.Response{status: status, body: resp_body}} ->
        Logger.warning("OAuth token request failed: status=#{status} body=#{inspect(resp_body)}")
        {:error, :exchange_failed}

      {:error, reason} ->
        Logger.error("OAuth HTTP error: #{inspect(reason)}")
        {:error, :exchange_failed}
    end
  end

  defp google_client_id do
    Application.get_env(:nora, :google_oauth)[:client_id] ||
      raise "Missing :google_oauth :client_id config"
  end

  defp google_client_secret do
    Application.get_env(:nora, :google_oauth)[:client_secret] ||
      raise "Missing :google_oauth :client_secret config"
  end
end
