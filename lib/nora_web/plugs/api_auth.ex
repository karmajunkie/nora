defmodule NoraWeb.Plugs.APIAuth do
  @moduledoc """
  Plug that authenticates API requests via Bearer token.

  Looks for an `Authorization: Bearer <token>` header and resolves the
  user by their stored `api_token`. Assigns the user to `conn.assigns.api_user`
  on success, or halts with a 401 JSON error on failure.
  """

  import Plug.Conn

  alias Nora.Accounts

  @behaviour Plug

  @impl true
  def init(opts), do: opts

  @impl true
  @spec call(Plug.Conn.t(), keyword()) :: Plug.Conn.t()
  def call(conn, _opts) do
    case get_bearer_token(conn) do
      {:ok, token} ->
        case Accounts.get_user_by_api_token(token) do
          nil ->
            conn
            |> put_resp_content_type("application/json")
            |> send_resp(401, Jason.encode!(%{error: "invalid_token"}))
            |> halt()

          user ->
            assign(conn, :api_user, user)
        end

      :missing ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp(401, Jason.encode!(%{error: "missing_token"}))
        |> halt()
    end
  end

  defp get_bearer_token(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token] -> {:ok, token}
      _ -> :missing
    end
  end
end
