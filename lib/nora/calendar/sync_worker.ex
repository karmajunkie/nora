defmodule Nora.Calendar.SyncWorker do
  @moduledoc """
  Oban worker that syncs events from Google Calendar into the local cache.

  Periodically pulls events from Google Calendar for a given user and
  upserts them into the local database. Events deleted in Google Calendar
  are removed from the local cache.
  """

  use Oban.Worker,
    queue: :calendar,
    max_attempts: 3

  alias Nora.Accounts
  alias Nora.Calendar

  require Logger

  @sync_window_days 30

  @impl Oban.Worker
  @doc "Sync Google Calendar events for a user into the local cache."
  @spec perform(Oban.Job.t()) :: :ok | {:error, term()}
  def perform(%Oban.Job{args: %{"user_id" => user_id}}) do
    with {:ok, oauth_token} <- Accounts.get_oauth_token(user_id, :google),
         {:ok, google_events} <- fetch_google_events(oauth_token.access_token) do
      sync_events(user_id, google_events)
      :ok
    end
  end

  defp fetch_google_events(access_token) do
    now = DateTime.utc_now()
    time_max = DateTime.add(now, @sync_window_days * 86_400, :second)
    google_api().list_events(access_token, now, time_max)
  end

  defp sync_events(user_id, google_events) do
    now = DateTime.utc_now()
    time_max = DateTime.add(now, @sync_window_days * 86_400, :second)

    # Upsert each Google event into local cache
    Enum.each(google_events, fn google_event ->
      case Calendar.upsert_from_google(user_id, google_event) do
        {:ok, _event} ->
          :ok

        {:error, reason} ->
          Logger.warning(
            "Failed to upsert Google event #{google_event["id"]} for user #{user_id}: #{inspect(reason)}"
          )
      end
    end)

    # Remove local events that are no longer in Google
    google_ids = Enum.map(google_events, & &1["id"])
    Calendar.remove_stale_events(user_id, google_ids, now, time_max)
  end

  defp google_api do
    Application.get_env(:nora, :google_calendar_api, Nora.Calendar.GoogleCalendarAPIClient)
  end
end
