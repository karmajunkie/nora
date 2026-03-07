defmodule Nora.Services.OpenWeatherMap do
  @moduledoc """
  OpenWeatherMap API implementation for weather data.

  Uses the One Call API 3.0 to fetch current conditions, 7-day forecast,
  and weather alerts. Requires an API key configured via
  `config :nora, :openweathermap_api_key`.
  """

  @behaviour Nora.Services.WeatherAPI

  require Logger

  @base_url "https://api.openweathermap.org/data/3.0/onecall"

  @impl Nora.Services.WeatherAPI
  @doc "Fetch current conditions and 7-day forecast from OpenWeatherMap."
  @spec fetch_forecast(float(), float()) ::
          {:ok, %{current: map(), daily: [map()]}} | {:error, term()}
  def fetch_forecast(lat, lon) do
    case make_request(lat, lon) do
      {:ok, body} ->
        {:ok, parse_forecast(body)}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @impl Nora.Services.WeatherAPI
  @doc "Fetch active weather alerts from OpenWeatherMap."
  @spec fetch_alerts(float(), float()) :: {:ok, [map()]} | {:error, term()}
  def fetch_alerts(lat, lon) do
    case make_request(lat, lon) do
      {:ok, body} ->
        {:ok, parse_alerts(body)}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp make_request(lat, lon) do
    api_key = Application.get_env(:nora, :openweathermap_api_key, "")

    url =
      "#{@base_url}?lat=#{lat}&lon=#{lon}&appid=#{api_key}&units=imperial&exclude=minutely,hourly"

    case Req.get(url) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        {:ok, body}

      {:ok, %Req.Response{status: status, body: body}} ->
        Logger.warning("OpenWeatherMap API returned #{status}: #{inspect(body)}")
        {:error, {:api_error, status}}

      {:error, reason} ->
        Logger.warning("OpenWeatherMap API request failed: #{inspect(reason)}")
        {:error, {:request_failed, reason}}
    end
  end

  defp parse_forecast(body) do
    current = parse_day(body["current"], Date.utc_today())

    daily =
      (body["daily"] || [])
      |> Enum.with_index()
      |> Enum.map(fn {day, idx} ->
        date = Date.add(Date.utc_today(), idx)
        parse_daily(day, date)
      end)

    %{current: current, daily: daily}
  end

  defp parse_day(nil, date) do
    %{
      date: date,
      high: 0,
      low: 0,
      conditions: "unknown",
      precipitation_chance: 0,
      icon: ""
    }
  end

  defp parse_day(data, date) do
    weather = List.first(data["weather"] || []) || %{}

    %{
      date: date,
      high: data["temp"] || 0,
      low: data["temp"] || 0,
      conditions: weather["description"] || "unknown",
      precipitation_chance: (data["pop"] || 0) * 100,
      icon: weather["icon"] || ""
    }
  end

  defp parse_daily(data, date) do
    weather = List.first(data["weather"] || []) || %{}
    temp = data["temp"] || %{}

    %{
      date: date,
      high: temp["max"] || 0,
      low: temp["min"] || 0,
      conditions: weather["description"] || "unknown",
      precipitation_chance: (data["pop"] || 0) * 100,
      icon: weather["icon"] || ""
    }
  end

  defp parse_alerts(body) do
    (body["alerts"] || [])
    |> Enum.map(fn alert ->
      %{
        event: alert["event"] || "Unknown",
        severity: alert["tags"] |> List.first() || "unknown",
        description: alert["description"] || "",
        starts_at: parse_timestamp(alert["start"]),
        ends_at: parse_timestamp(alert["end"])
      }
    end)
  end

  defp parse_timestamp(nil), do: nil

  defp parse_timestamp(unix) when is_integer(unix) do
    DateTime.from_unix!(unix)
  end
end
