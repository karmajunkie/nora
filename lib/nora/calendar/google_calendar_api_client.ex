defmodule Nora.Calendar.GoogleCalendarAPIClient do
  @moduledoc """
  Production implementation of `Nora.Calendar.GoogleCalendarAPI`.

  Uses `Req` to interact with the Google Calendar REST API v3.
  All requests require a valid OAuth access token.
  """

  @behaviour Nora.Calendar.GoogleCalendarAPI

  @base_url "https://www.googleapis.com/calendar/v3"

  require Logger

  @impl true
  @doc "List events from Google Calendar within a time range."
  @spec list_events(String.t(), DateTime.t(), DateTime.t()) ::
          {:ok, [map()]} | {:error, term()}
  def list_events(access_token, time_min, time_max) do
    url = "#{@base_url}/calendars/primary/events"

    params = %{
      timeMin: DateTime.to_iso8601(time_min),
      timeMax: DateTime.to_iso8601(time_max),
      singleEvents: true,
      orderBy: "startTime",
      maxResults: 2500
    }

    case Req.get(url, headers: auth_headers(access_token), params: params) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        {:ok, Map.get(body, "items", [])}

      {:ok, %Req.Response{status: status, body: body}} ->
        Logger.warning(
          "Google Calendar list_events failed: status=#{status} body=#{inspect(body)}"
        )

        {:error, {:api_error, status}}

      {:error, reason} ->
        Logger.error("Google Calendar list_events request failed: #{inspect(reason)}")
        {:error, reason}
    end
  end

  @impl true
  @doc "Create an event in Google Calendar."
  @spec create_event(String.t(), map()) :: {:ok, map()} | {:error, term()}
  def create_event(access_token, event_params) do
    url = "#{@base_url}/calendars/primary/events"

    case Req.post(url, headers: auth_headers(access_token), json: event_params) do
      {:ok, %Req.Response{status: status, body: body}} when status in [200, 201] ->
        {:ok, body}

      {:ok, %Req.Response{status: status, body: body}} ->
        Logger.warning(
          "Google Calendar create_event failed: status=#{status} body=#{inspect(body)}"
        )

        {:error, {:api_error, status}}

      {:error, reason} ->
        Logger.error("Google Calendar create_event request failed: #{inspect(reason)}")
        {:error, reason}
    end
  end

  @impl true
  @doc "Update an event in Google Calendar."
  @spec update_event(String.t(), String.t(), map()) :: {:ok, map()} | {:error, term()}
  def update_event(access_token, event_id, event_params) do
    url = "#{@base_url}/calendars/primary/events/#{event_id}"

    case Req.put(url, headers: auth_headers(access_token), json: event_params) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        {:ok, body}

      {:ok, %Req.Response{status: status, body: body}} ->
        Logger.warning(
          "Google Calendar update_event failed: status=#{status} body=#{inspect(body)}"
        )

        {:error, {:api_error, status}}

      {:error, reason} ->
        Logger.error("Google Calendar update_event request failed: #{inspect(reason)}")
        {:error, reason}
    end
  end

  @impl true
  @doc "Delete an event from Google Calendar."
  @spec delete_event(String.t(), String.t()) :: :ok | {:error, term()}
  def delete_event(access_token, event_id) do
    url = "#{@base_url}/calendars/primary/events/#{event_id}"

    case Req.delete(url, headers: auth_headers(access_token)) do
      {:ok, %Req.Response{status: status}} when status in [200, 204] ->
        :ok

      {:ok, %Req.Response{status: status, body: body}} ->
        Logger.warning(
          "Google Calendar delete_event failed: status=#{status} body=#{inspect(body)}"
        )

        {:error, {:api_error, status}}

      {:error, reason} ->
        Logger.error("Google Calendar delete_event request failed: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp auth_headers(access_token) do
    [{"authorization", "Bearer #{access_token}"}]
  end
end
