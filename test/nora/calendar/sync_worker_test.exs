defmodule Nora.Calendar.SyncWorkerTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Calendar
  alias Nora.Calendar.SyncWorker

  setup :verify_on_exit!

  setup do
    user = user_fixture()

    {:ok, _token} =
      Nora.Accounts.store_oauth_token(user.id, :google, %{
        access_token: "sync-access-token",
        refresh_token: "sync-refresh-token",
        expires_at: DateTime.add(DateTime.utc_now(), 3600, :second) |> DateTime.truncate(:second)
      })

    {:ok, user: user}
  end

  describe "perform/1" do
    test "fetches events and upserts into local cache", %{user: user} do
      Nora.Calendar.MockGoogleCalendarAPI
      |> expect(:list_events, fn access_token, _time_min, _time_max ->
        assert access_token == "sync-access-token"

        {:ok,
         [
           %{
             "id" => "google_sync_1",
             "summary" => "Synced Meeting",
             "start" => %{"dateTime" => "2026-03-07T10:00:00Z"},
             "end" => %{"dateTime" => "2026-03-07T11:00:00Z"},
             "location" => "Office",
             "attendees" => [%{"email" => "colleague@example.com"}]
           },
           %{
             "id" => "google_sync_2",
             "summary" => "Lunch",
             "start" => %{"dateTime" => "2026-03-07T12:00:00Z"},
             "end" => %{"dateTime" => "2026-03-07T13:00:00Z"}
           }
         ]}
      end)

      job = %Oban.Job{args: %{"user_id" => user.id}}
      assert :ok = SyncWorker.perform(job)

      # Verify events were created locally
      events =
        Calendar.list_events(user.id, ~U[2026-03-07 00:00:00Z], ~U[2026-03-08 00:00:00Z])

      assert length(events) == 2
      titles = Enum.map(events, & &1.title)
      assert "Synced Meeting" in titles
      assert "Lunch" in titles

      synced = Enum.find(events, &(&1.title == "Synced Meeting"))
      assert synced.google_id == "google_sync_1"
      assert synced.location == "Office"
    end

    test "upserts existing events by google_id", %{user: user} do
      # Create an existing local event
      {:ok, _existing} =
        Calendar.create_event(%{
          user_id: user.id,
          title: "Old Title",
          start_time: ~U[2026-03-07 10:00:00Z],
          end_time: ~U[2026-03-07 11:00:00Z],
          google_id: "google_upsert_1"
        })

      Nora.Calendar.MockGoogleCalendarAPI
      |> expect(:list_events, fn _token, _min, _max ->
        {:ok,
         [
           %{
             "id" => "google_upsert_1",
             "summary" => "Updated Title",
             "start" => %{"dateTime" => "2026-03-07T10:00:00Z"},
             "end" => %{"dateTime" => "2026-03-07T11:30:00Z"}
           }
         ]}
      end)

      job = %Oban.Job{args: %{"user_id" => user.id}}
      assert :ok = SyncWorker.perform(job)

      events =
        Calendar.list_events(user.id, ~U[2026-03-07 00:00:00Z], ~U[2026-03-08 00:00:00Z])

      assert length(events) == 1
      assert hd(events).title == "Updated Title"
      assert hd(events).end_time == ~U[2026-03-07 11:30:00Z]
    end

    test "removes events deleted in Google from local cache", %{user: user} do
      {:ok, _event} =
        Calendar.create_event(%{
          user_id: user.id,
          title: "Will Be Removed",
          start_time: ~U[2026-03-07 10:00:00Z],
          end_time: ~U[2026-03-07 11:00:00Z],
          google_id: "google_deleted_1"
        })

      # Google returns empty list — event was deleted
      Nora.Calendar.MockGoogleCalendarAPI
      |> expect(:list_events, fn _token, _min, _max ->
        {:ok, []}
      end)

      job = %Oban.Job{args: %{"user_id" => user.id}}
      assert :ok = SyncWorker.perform(job)

      events =
        Calendar.list_events(user.id, ~U[2026-03-07 00:00:00Z], ~U[2026-03-08 00:00:00Z])

      assert events == []
    end

    test "handles OAuth token refresh on 401", %{user: user} do
      # Simulate expired token — get_oauth_token auto-refreshes
      # We need to set token as expired so auto-refresh kicks in
      {:ok, _token} =
        Nora.Accounts.store_oauth_token(user.id, :google, %{
          access_token: "expired-token",
          refresh_token: "refresh-token",
          expires_at:
            DateTime.add(DateTime.utc_now(), -100, :second) |> DateTime.truncate(:second)
        })

      # Mock the OAuth refresh
      Nora.Accounts.MockOAuthHTTP
      |> expect(:refresh_token, fn :google, "refresh-token" ->
        {:ok, %{access_token: "refreshed-token", expires_in: 3600, token_type: "Bearer"}}
      end)

      Nora.Calendar.MockGoogleCalendarAPI
      |> expect(:list_events, fn access_token, _min, _max ->
        assert access_token == "refreshed-token"
        {:ok, []}
      end)

      job = %Oban.Job{args: %{"user_id" => user.id}}
      assert :ok = SyncWorker.perform(job)
    end

    test "GoogleAPI errors return error without crashing", %{user: user} do
      Nora.Calendar.MockGoogleCalendarAPI
      |> expect(:list_events, fn _token, _min, _max ->
        {:error, {:api_error, 500}}
      end)

      job = %Oban.Job{args: %{"user_id" => user.id}}
      assert {:error, {:api_error, 500}} = SyncWorker.perform(job)
    end
  end
end
