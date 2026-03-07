defmodule Nora.Services.WeatherTest do
  use ExUnit.Case

  import Mox

  alias Nora.Services.Weather

  setup :set_mox_global
  setup :verify_on_exit!

  @today Date.utc_today()
  @tomorrow Date.add(@today, 1)

  @sample_current %{
    date: @today,
    high: 75,
    low: 58,
    conditions: "partly cloudy",
    precipitation_chance: 20,
    icon: "02d"
  }

  @sample_daily [
    %{
      date: @today,
      high: 75,
      low: 58,
      conditions: "partly cloudy",
      precipitation_chance: 20,
      icon: "02d"
    },
    %{
      date: @tomorrow,
      high: 80,
      low: 62,
      conditions: "sunny",
      precipitation_chance: 5,
      icon: "01d"
    }
  ]

  @sample_alerts [
    %{
      event: "Heat Advisory",
      severity: "moderate",
      description: "Temperatures expected to exceed 100°F",
      starts_at: ~U[2026-03-07 12:00:00Z],
      ends_at: ~U[2026-03-07 22:00:00Z]
    }
  ]

  defp load_weather_data(opts \\ []) do
    alerts = Keyword.get(opts, :alerts, [])

    Nora.Services.MockWeatherAPI
    |> expect(:fetch_forecast, fn _lat, _lon ->
      {:ok, %{current: @sample_current, daily: @sample_daily}}
    end)
    |> expect(:fetch_alerts, fn _lat, _lon ->
      {:ok, alerts}
    end)

    Weather.refresh()
    _ = :sys.get_state(Weather)
  end

  describe "get_today/0" do
    test "returns today's forecast after data is fetched" do
      load_weather_data()

      assert {:ok, forecast} = Weather.get_today()
      assert forecast.high == 75
      assert forecast.low == 58
      assert forecast.conditions == "partly cloudy"
      assert forecast.precipitation_chance == 20
    end
  end

  describe "get_forecast/1" do
    test "returns forecast for a specific date within range" do
      load_weather_data()

      assert {:ok, forecast} = Weather.get_forecast(@tomorrow)
      assert forecast.high == 80
      assert forecast.low == 62
      assert forecast.conditions == "sunny"
    end

    test "returns {:error, :not_found} for a date outside forecast range" do
      load_weather_data()

      far_future = Date.add(@today, 30)
      assert {:error, :not_found} = Weather.get_forecast(far_future)
    end
  end

  describe "get_alerts/0" do
    test "returns active weather alerts" do
      load_weather_data(alerts: @sample_alerts)

      assert {:ok, alerts} = Weather.get_alerts()
      assert length(alerts) == 1

      alert = List.first(alerts)
      assert alert.event == "Heat Advisory"
      assert alert.severity == "moderate"
    end

    test "returns empty list when no alerts" do
      load_weather_data()

      assert {:ok, []} = Weather.get_alerts()
    end
  end

  describe "refresh/0" do
    test "updates cached data with fresh API response" do
      load_weather_data()

      updated_current = %{@sample_current | high: 85, conditions: "sunny"}

      Nora.Services.MockWeatherAPI
      |> expect(:fetch_forecast, fn _lat, _lon ->
        {:ok, %{current: updated_current, daily: @sample_daily}}
      end)
      |> expect(:fetch_alerts, fn _lat, _lon ->
        {:ok, @sample_alerts}
      end)

      Weather.refresh()
      _ = :sys.get_state(Weather)

      assert {:ok, forecast} = Weather.get_today()
      assert forecast.high == 85
      assert forecast.conditions == "sunny"

      assert {:ok, alerts} = Weather.get_alerts()
      assert length(alerts) == 1
    end
  end

  describe "API error handling" do
    test "keeps stale cache when forecast API fails on refresh" do
      load_weather_data()

      assert {:ok, forecast} = Weather.get_today()
      assert forecast.high == 75

      Nora.Services.MockWeatherAPI
      |> expect(:fetch_forecast, fn _lat, _lon -> {:error, :api_error} end)
      |> expect(:fetch_alerts, fn _lat, _lon -> {:error, :api_error} end)

      Weather.refresh()
      _ = :sys.get_state(Weather)

      assert {:ok, forecast} = Weather.get_today()
      assert forecast.high == 75
    end

    test "keeps stale alerts when alerts API fails on refresh" do
      load_weather_data(alerts: @sample_alerts)

      assert {:ok, [_alert]} = Weather.get_alerts()

      Nora.Services.MockWeatherAPI
      |> expect(:fetch_forecast, fn _lat, _lon ->
        {:ok, %{current: @sample_current, daily: @sample_daily}}
      end)
      |> expect(:fetch_alerts, fn _lat, _lon -> {:error, :timeout} end)

      Weather.refresh()
      _ = :sys.get_state(Weather)

      assert {:ok, [alert]} = Weather.get_alerts()
      assert alert.event == "Heat Advisory"
    end
  end
end
