defmodule Nora.Services.WeatherAPI do
  @moduledoc """
  Behaviour for weather API providers.

  Defines the callbacks that any weather API implementation must provide.
  The default implementation uses OpenWeatherMap, but any provider can be
  swapped in via configuration.
  """

  @typedoc "Weather forecast data for a single day."
  @type forecast :: %{
          date: Date.t(),
          high: number(),
          low: number(),
          conditions: String.t(),
          precipitation_chance: number(),
          icon: String.t()
        }

  @typedoc "A weather alert (severe weather, freeze warnings, etc.)."
  @type alert :: %{
          event: String.t(),
          severity: String.t(),
          description: String.t(),
          starts_at: DateTime.t() | nil,
          ends_at: DateTime.t() | nil
        }

  @doc "Fetch current conditions and 7-day forecast for a location."
  @callback fetch_forecast(lat :: float(), lon :: float()) ::
              {:ok, %{current: forecast(), daily: [forecast()]}} | {:error, term()}

  @doc "Fetch active weather alerts for a location."
  @callback fetch_alerts(lat :: float(), lon :: float()) ::
              {:ok, [alert()]} | {:error, term()}
end
