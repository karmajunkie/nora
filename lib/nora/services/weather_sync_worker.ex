defmodule Nora.Services.WeatherSyncWorker do
  @moduledoc """
  Oban worker that refreshes the weather cache every 6 hours.

  Triggers `Nora.Services.Weather.refresh/0` to fetch fresh data from
  the configured weather API provider.
  """

  use Oban.Worker,
    queue: :default,
    max_attempts: 3

  alias Nora.Services.Weather

  require Logger

  @impl Oban.Worker
  @doc "Refresh the weather cache."
  @spec perform(Oban.Job.t()) :: :ok
  def perform(%Oban.Job{}) do
    Logger.info("Weather sync: refreshing forecast cache")
    Weather.refresh()
    :ok
  end
end
