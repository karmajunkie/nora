defmodule Nora.Services.WeatherSyncWorkerTest do
  use ExUnit.Case

  import Mox

  alias Nora.Services.Weather
  alias Nora.Services.WeatherSyncWorker

  setup :set_mox_global
  setup :verify_on_exit!

  @sample_current %{
    date: Date.utc_today(),
    high: 72,
    low: 55,
    conditions: "clear sky",
    precipitation_chance: 0,
    icon: "01d"
  }

  test "perform/1 refreshes the weather cache" do
    # Load initial data
    Nora.Services.MockWeatherAPI
    |> expect(:fetch_forecast, fn _lat, _lon ->
      {:ok, %{current: @sample_current, daily: []}}
    end)
    |> expect(:fetch_alerts, fn _lat, _lon -> {:ok, []} end)

    Weather.refresh()
    _ = :sys.get_state(Weather)

    # Now expect the refresh call from the worker
    updated = %{@sample_current | high: 85}

    Nora.Services.MockWeatherAPI
    |> expect(:fetch_forecast, fn _lat, _lon ->
      {:ok, %{current: updated, daily: []}}
    end)
    |> expect(:fetch_alerts, fn _lat, _lon -> {:ok, []} end)

    assert :ok = WeatherSyncWorker.perform(%Oban.Job{args: %{}})

    # Wait for the async refresh to complete
    _ = :sys.get_state(Weather)

    assert {:ok, forecast} = Weather.get_today()
    assert forecast.high == 85
  end
end
