defmodule Nora.CalendarTest do
  use Nora.DataCase

  alias Nora.Calendar
  alias Nora.Calendar.Event

  import Nora.AccountsFixtures

  setup do
    user = user_fixture()
    other_user = user_fixture()
    {:ok, user: user, other_user: other_user}
  end

  describe "create_event/1" do
    test "creates an event with valid attributes", %{user: user} do
      attrs = %{
        user_id: user.id,
        title: "Doctor Appointment",
        start_time: ~U[2026-03-07 10:00:00Z],
        end_time: ~U[2026-03-07 11:00:00Z],
        privacy_tier: :private
      }

      assert {:ok, %Event{} = event} = Calendar.create_event(attrs)
      assert event.title == "Doctor Appointment"
      assert event.user_id == user.id
      assert event.privacy_tier == :private
    end

    test "returns error with invalid attributes" do
      assert {:error, %Ecto.Changeset{}} = Calendar.create_event(%{title: nil})
    end
  end

  describe "get_event/1" do
    test "returns the event with the given id", %{user: user} do
      {:ok, event} = create_event(user, %{title: "Dentist"})
      assert Calendar.get_event(event.id).title == "Dentist"
    end

    test "returns nil for non-existent event" do
      assert Calendar.get_event(999_999) == nil
    end
  end

  describe "update_event/2" do
    test "updates an event with valid attributes", %{user: user} do
      {:ok, event} = create_event(user, %{title: "Old Title"})
      assert {:ok, updated} = Calendar.update_event(event, %{title: "New Title"})
      assert updated.title == "New Title"
    end

    test "returns error with invalid attributes", %{user: user} do
      {:ok, event} = create_event(user, %{title: "Test"})
      assert {:error, %Ecto.Changeset{}} = Calendar.update_event(event, %{title: nil})
    end
  end

  describe "list_events/3" do
    test "returns events within the date range for the given user", %{user: user} do
      {:ok, _} =
        create_event(user, %{
          title: "In Range",
          start_time: ~U[2026-03-07 10:00:00Z],
          end_time: ~U[2026-03-07 11:00:00Z]
        })

      {:ok, _} =
        create_event(user, %{
          title: "Out of Range",
          start_time: ~U[2026-03-10 10:00:00Z],
          end_time: ~U[2026-03-10 11:00:00Z]
        })

      events = Calendar.list_events(user.id, ~U[2026-03-07 00:00:00Z], ~U[2026-03-08 00:00:00Z])
      assert length(events) == 1
      assert hd(events).title == "In Range"
    end

    test "returns empty list when no events exist", %{user: user} do
      events = Calendar.list_events(user.id, ~U[2026-03-07 00:00:00Z], ~U[2026-03-08 00:00:00Z])
      assert events == []
    end

    test "does not return events belonging to other users", %{user: user, other_user: other_user} do
      {:ok, _} =
        create_event(user, %{
          title: "User Event",
          start_time: ~U[2026-03-07 10:00:00Z],
          end_time: ~U[2026-03-07 11:00:00Z]
        })

      {:ok, _} =
        create_event(other_user, %{
          title: "Other Event",
          start_time: ~U[2026-03-07 10:00:00Z],
          end_time: ~U[2026-03-07 11:00:00Z]
        })

      events = Calendar.list_events(user.id, ~U[2026-03-07 00:00:00Z], ~U[2026-03-08 00:00:00Z])
      assert length(events) == 1
      assert hd(events).title == "User Event"
    end

    test "events outside the queried range are not returned", %{user: user} do
      {:ok, _} =
        create_event(user, %{
          title: "Before",
          start_time: ~U[2026-03-05 10:00:00Z],
          end_time: ~U[2026-03-05 11:00:00Z]
        })

      {:ok, _} =
        create_event(user, %{
          title: "After",
          start_time: ~U[2026-03-12 10:00:00Z],
          end_time: ~U[2026-03-12 11:00:00Z]
        })

      {:ok, _} =
        create_event(user, %{
          title: "Inside",
          start_time: ~U[2026-03-07 10:00:00Z],
          end_time: ~U[2026-03-07 11:00:00Z]
        })

      events = Calendar.list_events(user.id, ~U[2026-03-07 00:00:00Z], ~U[2026-03-08 00:00:00Z])
      assert length(events) == 1
      assert hd(events).title == "Inside"
    end
  end

  describe "detect_conflicts/3" do
    test "catches overlapping events for the same user", %{user: user} do
      {:ok, _} =
        create_event(user, %{
          title: "Meeting",
          start_time: ~U[2026-03-07 10:00:00Z],
          end_time: ~U[2026-03-07 11:00:00Z]
        })

      conflicts =
        Calendar.detect_conflicts(user.id, ~U[2026-03-07 10:30:00Z], ~U[2026-03-07 11:30:00Z])

      assert length(conflicts) == 1
      assert hd(conflicts).title == "Meeting"
    end

    test "returns empty list when no conflicts exist", %{user: user} do
      {:ok, _} =
        create_event(user, %{
          title: "Meeting",
          start_time: ~U[2026-03-07 10:00:00Z],
          end_time: ~U[2026-03-07 11:00:00Z]
        })

      conflicts =
        Calendar.detect_conflicts(user.id, ~U[2026-03-07 12:00:00Z], ~U[2026-03-07 13:00:00Z])

      assert conflicts == []
    end

    test "cross-user conflict detection works", %{user: user, other_user: other_user} do
      {:ok, _} =
        create_event(other_user, %{
          title: "Partner Meeting",
          start_time: ~U[2026-03-07 10:00:00Z],
          end_time: ~U[2026-03-07 11:00:00Z]
        })

      conflicts =
        Calendar.detect_conflicts(
          [user.id, other_user.id],
          ~U[2026-03-07 10:30:00Z],
          ~U[2026-03-07 11:30:00Z]
        )

      assert length(conflicts) == 1
      assert hd(conflicts).title == "Partner Meeting"
    end

    test "adjacent events are not conflicts", %{user: user} do
      {:ok, _} =
        create_event(user, %{
          title: "Meeting",
          start_time: ~U[2026-03-07 10:00:00Z],
          end_time: ~U[2026-03-07 11:00:00Z]
        })

      # New event starts exactly when old one ends — no conflict
      conflicts =
        Calendar.detect_conflicts(user.id, ~U[2026-03-07 11:00:00Z], ~U[2026-03-07 12:00:00Z])

      assert conflicts == []
    end
  end

  describe "list_events_with_privacy/3" do
    test "work calendar events are redacted to busy for non-owner", %{
      user: user,
      other_user: other_user
    } do
      {:ok, _} =
        create_event(user, %{
          title: "Confidential Strategy Meeting",
          start_time: ~U[2026-03-07 10:00:00Z],
          end_time: ~U[2026-03-07 11:00:00Z],
          privacy_tier: :strategic,
          location: "Boardroom"
        })

      events =
        Calendar.list_events_with_privacy(
          user.id,
          other_user.id,
          ~U[2026-03-07 00:00:00Z],
          ~U[2026-03-08 00:00:00Z]
        )

      assert length(events) == 1
      event = hd(events)
      assert event.title == "busy"
      refute Map.has_key?(event, :location) and event.location == "Boardroom"
    end

    test "owner sees their own strategic events fully", %{user: user} do
      {:ok, _} =
        create_event(user, %{
          title: "Confidential Strategy Meeting",
          start_time: ~U[2026-03-07 10:00:00Z],
          end_time: ~U[2026-03-07 11:00:00Z],
          privacy_tier: :strategic
        })

      events =
        Calendar.list_events_with_privacy(
          user.id,
          user.id,
          ~U[2026-03-07 00:00:00Z],
          ~U[2026-03-08 00:00:00Z]
        )

      assert length(events) == 1
      assert hd(events).title == "Confidential Strategy Meeting"
    end

    test "shared events are visible to everyone", %{user: user, other_user: other_user} do
      {:ok, _} =
        create_event(user, %{
          title: "Family Dinner",
          start_time: ~U[2026-03-07 18:00:00Z],
          end_time: ~U[2026-03-07 19:00:00Z],
          privacy_tier: :shared
        })

      events =
        Calendar.list_events_with_privacy(
          user.id,
          other_user.id,
          ~U[2026-03-07 00:00:00Z],
          ~U[2026-03-08 00:00:00Z]
        )

      assert length(events) == 1
      assert hd(events).title == "Family Dinner"
    end

    test "private events are hidden from non-owner", %{user: user, other_user: other_user} do
      {:ok, _} =
        create_event(user, %{
          title: "Therapy Session",
          start_time: ~U[2026-03-07 14:00:00Z],
          end_time: ~U[2026-03-07 15:00:00Z],
          privacy_tier: :private
        })

      events =
        Calendar.list_events_with_privacy(
          user.id,
          other_user.id,
          ~U[2026-03-07 00:00:00Z],
          ~U[2026-03-08 00:00:00Z]
        )

      assert events == []
    end
  end

  # ── Helpers ──────────────────────────────────────────────

  defp create_event(user, attrs) do
    defaults = %{
      user_id: user.id,
      title: "Test Event",
      start_time: ~U[2026-03-07 09:00:00Z],
      end_time: ~U[2026-03-07 10:00:00Z]
    }

    Calendar.create_event(Map.merge(defaults, attrs))
  end
end
