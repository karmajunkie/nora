defmodule Nora.Email.GmailAPIClient do
  @moduledoc """
  Production implementation of the Gmail API behaviour using Req.

  Fetches email messages via the Gmail REST API with `gmail.readonly` scope.
  """

  @behaviour Nora.Email.GmailAPI

  @base_url "https://www.googleapis.com/gmail/v1"

  require Logger

  @impl true
  @spec list_messages(String.t(), keyword()) :: {:ok, [map()]} | {:error, term()}
  def list_messages(access_token, opts \\ []) do
    url = "#{@base_url}/users/me/messages"

    params =
      opts
      |> Keyword.take([:q, :maxResults, :pageToken])
      |> Enum.into(%{})

    case Req.get(url, headers: auth_headers(access_token), params: params) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        {:ok, Map.get(body, "messages", [])}

      {:ok, %Req.Response{status: status, body: body}} ->
        Logger.warning("Gmail list_messages failed: status=#{status} body=#{inspect(body)}")
        {:error, {:api_error, status}}

      {:error, reason} ->
        Logger.error("Gmail list_messages request failed: #{inspect(reason)}")
        {:error, reason}
    end
  end

  @impl true
  @spec get_message(String.t(), String.t()) :: {:ok, map()} | {:error, term()}
  def get_message(access_token, message_id) do
    url = "#{@base_url}/users/me/messages/#{message_id}"
    params = %{format: "metadata", metadataHeaders: "From,To,Subject"}

    case Req.get(url, headers: auth_headers(access_token), params: params) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        {:ok, body}

      {:ok, %Req.Response{status: status, body: body}} ->
        Logger.warning("Gmail get_message failed: status=#{status} body=#{inspect(body)}")
        {:error, {:api_error, status}}

      {:error, reason} ->
        Logger.error("Gmail get_message request failed: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp auth_headers(access_token) do
    [{"authorization", "Bearer #{access_token}"}]
  end
end
