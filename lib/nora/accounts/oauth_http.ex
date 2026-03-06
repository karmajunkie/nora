defmodule Nora.Accounts.OAuthHTTP do
  @moduledoc """
  Behaviour for OAuth HTTP operations (token exchange, refresh).

  This abstraction allows mocking in tests while using real HTTP
  calls in production via `Nora.Accounts.OAuthHTTPClient`.
  """

  @type provider :: :google | :asana
  @type token_response :: %{
          access_token: String.t(),
          refresh_token: String.t() | nil,
          expires_in: integer(),
          token_type: String.t()
        }

  @doc "Exchange an authorization code for tokens."
  @callback exchange_code(provider(), String.t(), String.t()) ::
              {:ok, token_response()} | {:error, term()}

  @doc "Refresh an expired access token using a refresh token."
  @callback refresh_token(provider(), String.t()) ::
              {:ok, token_response()} | {:error, term()}
end
