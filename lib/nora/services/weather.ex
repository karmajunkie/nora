defmodule Nora.Services.Weather do
  @moduledoc """
  GenServer that polls a weather API and caches the forecast.

  Fetches current conditions, a 7-day forecast, and active weather alerts
  for the configured location. Other agents (BriefingAgent, MealPlannerAgent,
  CalendarAgent, FamilyCoordinatorAgent) query this service for weather context.

  The cache is refreshed on startup and every 6 hours via an Oban worker.
  API errors do not crash the GenServer — stale cached data is served instead.
  """

  use GenServer

  alias Nora.Config

  require Logger

  @type state :: %{
          current: map() | nil,
          daily: [map()],
          alerts: [map()],
          last_updated: DateTime.t() | nil
        }

  # ── Public API ──────────────────────────────────────────────

  @doc "Start the Weather service."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Get today's weather forecast.

  Returns `{:ok, forecast}` with high, low, conditions, and precipitation
  chance, or `{:error, :unavailable}` if no data has been fetched yet.
  """
  @spec get_today() :: {:ok, map()} | {:error, :unavailable}
  def get_today do
    GenServer.call(__MODULE__, :get_today)
  end

  @doc """
  Get the forecast for a specific date.

  Returns `{:ok, forecast}` or `{:error, :not_found}` if the date is
  outside the cached forecast range (typically 7 days).
  """
  @spec get_forecast(Date.t()) :: {:ok, map()} | {:error, :not_found}
  def get_forecast(date) do
    GenServer.call(__MODULE__, {:get_forecast, date})
  end

  @doc """
  Get active weather alerts (severe weather, freeze warnings, etc.).

  Returns `{:ok, alerts}` which may be an empty list.
  """
  @spec get_alerts() :: {:ok, [map()]}
  def get_alerts do
    GenServer.call(__MODULE__, :get_alerts)
  end

  @doc """
  Force a cache refresh by fetching fresh data from the weather API.

  Called by the Oban worker on a schedule, or manually when needed.
  Returns `:ok`.
  """
  @spec refresh() :: :ok
  def refresh do
    GenServer.cast(__MODULE__, :refresh)
  end

  # ── GenServer Callbacks ────────────────────────────────────

  @impl GenServer
  def init(opts) do
    state = %{
      current: nil,
      daily: [],
      alerts: [],
      last_updated: nil
    }

    # Fetch initial data asynchronously to avoid blocking startup.
    # Skip auto-fetch when skip_initial_fetch: true (used in tests).
    unless Keyword.get(opts, :skip_initial_fetch, false) do
      send(self(), :fetch_weather)
    end

    {:ok, state}
  end

  @impl GenServer
  def handle_call(:get_today, _from, state) do
    case state.current do
      nil -> {:reply, {:error, :unavailable}, state}
      current -> {:reply, {:ok, current}, state}
    end
  end

  def handle_call({:get_forecast, date}, _from, state) do
    result = Enum.find(state.daily, fn day -> day.date == date end)

    case result do
      nil -> {:reply, {:error, :not_found}, state}
      forecast -> {:reply, {:ok, forecast}, state}
    end
  end

  def handle_call(:get_alerts, _from, state) do
    {:reply, {:ok, state.alerts}, state}
  end

  @impl GenServer
  def handle_cast(:refresh, state) do
    {:noreply, do_fetch(state)}
  end

  @impl GenServer
  def handle_info(:fetch_weather, state) do
    {:noreply, do_fetch(state)}
  end

  # ── Private ────────────────────────────────────────────────

  defp do_fetch(state) do
    provider = Config.weather_api_provider()
    location = Config.location()
    lat = location.lat
    lon = location.lon

    state
    |> fetch_forecast(provider, lat, lon)
    |> fetch_alerts(provider, lat, lon)
  end

  defp fetch_forecast(state, provider, lat, lon) do
    case provider.fetch_forecast(lat, lon) do
      {:ok, %{current: current, daily: daily}} ->
        Logger.debug("Weather forecast updated successfully")
        %{state | current: current, daily: daily, last_updated: DateTime.utc_now()}

      {:error, reason} ->
        Logger.warning("Failed to fetch weather forecast: #{inspect(reason)}")
        # Keep stale data on error
        state
    end
  end

  defp fetch_alerts(state, provider, lat, lon) do
    case provider.fetch_alerts(lat, lon) do
      {:ok, alerts} ->
        %{state | alerts: alerts}

      {:error, reason} ->
        Logger.warning("Failed to fetch weather alerts: #{inspect(reason)}")
        state
    end
  end
end
