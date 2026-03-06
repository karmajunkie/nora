defmodule Nora.Calendar.AgentGoogleTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Approval.Manager, as: ApprovalManager
  alias Nora.Calendar
  alias Nora.Calendar.Agent, as: CalendarAgent

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()
    # Store an OAuth token for the user
    {:ok, _token} =
      Nora.Accounts.store_oauth_token(user.id, :google, %{
        access_token: "test-access-token",
        refresh_token: "test-refresh-token",
        expires_at: DateTime.add(DateTime.utc_now(), 3600, :second) |> DateTime.truncate(:second)
      })

    {:ok, user: user}
  end

  describe "propose_create_event/2" do
    test "creates approval then executes Google API on approval", %{user: user} do
      # Mock SMS for approval flow
      Nora.Channels.MockSMS
      |> stub(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "test"}} end)

      # Mock Google Calendar API — called when approval is approved
      Nora.Calendar.MockGoogleCalendarAPI
      |> expect(:create_event, fn access_token, params ->
        assert access_token == "test-access-token"
        assert params["summary"] == "Team Standup"

        {:ok,
         %{
           "id" => "google_evt_123",
           "summary" => "Team Standup",
           "start" => %{"dateTime" => "2026-03-07T10:00:00Z"},
           "end" => %{"dateTime" => "2026-03-07T10:30:00Z"}
         }}
      end)

      event_attrs = %{
        "title" => "Team Standup",
        "start_time" => "2026-03-07T10:00:00Z",
        "end_time" => "2026-03-07T10:30:00Z"
      }

      assert {:ok, approval} = CalendarAgent.propose_create_event(user.id, event_attrs)
      assert approval.status == :pending
      assert approval.agent == "calendar"
      assert approval.action_type == "create_event"

      # Simulate user approving
      assert {:ok, approved} = ApprovalManager.handle_response(approval.id, "1")
      assert approved.status == :approved

      # Verify event was created locally
      events = Calendar.list_events(user.id, ~U[2026-03-07 00:00:00Z], ~U[2026-03-08 00:00:00Z])
      assert length(events) == 1
      assert hd(events).title == "Team Standup"
      assert hd(events).google_id == "google_evt_123"
    end

    test "returns error when user has no OAuth token" do
      user = user_fixture()

      Nora.Channels.MockSMS
      |> stub(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "test"}} end)

      result = CalendarAgent.propose_create_event(user.id, %{"title" => "Test"})
      assert {:error, :no_google_token} = result
    end
  end

  describe "propose_update_event/3" do
    test "creates approval then updates in Google on approval", %{user: user} do
      # Create a local event first
      {:ok, event} =
        Calendar.create_event(%{
          user_id: user.id,
          title: "Old Title",
          start_time: ~U[2026-03-07 10:00:00Z],
          end_time: ~U[2026-03-07 11:00:00Z],
          google_id: "google_evt_456"
        })

      Nora.Channels.MockSMS
      |> stub(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "test"}} end)

      Nora.Calendar.MockGoogleCalendarAPI
      |> expect(:update_event, fn access_token, event_id, params ->
        assert access_token == "test-access-token"
        assert event_id == "google_evt_456"
        assert params["summary"] == "New Title"

        {:ok,
         %{
           "id" => "google_evt_456",
           "summary" => "New Title",
           "start" => %{"dateTime" => "2026-03-07T10:00:00Z"},
           "end" => %{"dateTime" => "2026-03-07T11:00:00Z"}
         }}
      end)

      update_attrs = %{"title" => "New Title"}

      assert {:ok, approval} = CalendarAgent.propose_update_event(user.id, event.id, update_attrs)
      assert approval.status == :pending

      # Approve
      assert {:ok, _} = ApprovalManager.handle_response(approval.id, "1")

      # Verify local event was updated
      updated = Calendar.get_event(event.id)
      assert updated.title == "New Title"
    end
  end

  describe "propose_delete_event/2" do
    test "creates approval then deletes from Google on approval", %{user: user} do
      {:ok, event} =
        Calendar.create_event(%{
          user_id: user.id,
          title: "To Delete",
          start_time: ~U[2026-03-07 10:00:00Z],
          end_time: ~U[2026-03-07 11:00:00Z],
          google_id: "google_evt_789"
        })

      Nora.Channels.MockSMS
      |> stub(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "test"}} end)

      Nora.Calendar.MockGoogleCalendarAPI
      |> expect(:delete_event, fn access_token, event_id ->
        assert access_token == "test-access-token"
        assert event_id == "google_evt_789"
        :ok
      end)

      assert {:ok, approval} = CalendarAgent.propose_delete_event(user.id, event.id)
      assert approval.status == :pending

      # Approve
      assert {:ok, _} = ApprovalManager.handle_response(approval.id, "1")

      # Verify local event was deleted
      assert Calendar.get_event(event.id) == nil
    end
  end

  describe "Google API error handling" do
    test "GoogleAPI error does not crash the agent on create", %{user: user} do
      Nora.Channels.MockSMS
      |> stub(:send_message, fn _to, _body, _opts -> {:ok, %{sid: "test"}} end)

      Nora.Calendar.MockGoogleCalendarAPI
      |> expect(:create_event, fn _token, _params ->
        {:error, {:api_error, 500}}
      end)

      event_attrs = %{
        "title" => "Will Fail",
        "start_time" => "2026-03-07T10:00:00Z",
        "end_time" => "2026-03-07T10:30:00Z"
      }

      assert {:ok, approval} = CalendarAgent.propose_create_event(user.id, event_attrs)

      # Approve — callback should handle the error gracefully
      assert {:ok, _} = ApprovalManager.handle_response(approval.id, "1")

      # No event should be created locally
      events = Calendar.list_events(user.id, ~U[2026-03-07 00:00:00Z], ~U[2026-03-08 00:00:00Z])
      assert events == []
    end
  end
end
