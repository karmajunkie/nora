defmodule Nora.Calendar.EventTest do
  use Nora.DataCase

  alias Nora.Calendar.Event

  import Nora.AccountsFixtures

  describe "changeset/2" do
    test "valid changeset with all required fields" do
      user = user_fixture()

      attrs = %{
        user_id: user.id,
        title: "Team Standup",
        start_time: ~U[2026-03-07 09:00:00Z],
        end_time: ~U[2026-03-07 09:30:00Z]
      }

      changeset = Event.changeset(%Event{}, attrs)
      assert changeset.valid?
    end

    test "valid changeset with all fields" do
      user = user_fixture()

      attrs = %{
        user_id: user.id,
        title: "Team Standup",
        start_time: ~U[2026-03-07 09:00:00Z],
        end_time: ~U[2026-03-07 09:30:00Z],
        google_id: "google_event_123",
        location: "Conference Room A",
        attendees: ["alice@example.com", "bob@example.com"],
        recurrence: "RRULE:FREQ=DAILY",
        privacy_tier: :strategic,
        synced_at: ~U[2026-03-07 08:00:00Z]
      }

      changeset = Event.changeset(%Event{}, attrs)
      assert changeset.valid?
    end

    test "requires title" do
      changeset =
        Event.changeset(%Event{}, %{
          start_time: ~U[2026-03-07 09:00:00Z],
          end_time: ~U[2026-03-07 09:30:00Z]
        })

      assert %{title: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires start_time" do
      changeset = Event.changeset(%Event{}, %{title: "Test", end_time: ~U[2026-03-07 09:30:00Z]})
      assert %{start_time: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires end_time" do
      changeset =
        Event.changeset(%Event{}, %{title: "Test", start_time: ~U[2026-03-07 09:00:00Z]})

      assert %{end_time: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires user_id" do
      changeset =
        Event.changeset(%Event{}, %{
          title: "Test",
          start_time: ~U[2026-03-07 09:00:00Z],
          end_time: ~U[2026-03-07 09:30:00Z]
        })

      assert %{user_id: ["can't be blank"]} = errors_on(changeset)
    end

    test "validates privacy_tier is one of the allowed values" do
      changeset = Event.changeset(%Event{}, %{privacy_tier: :invalid})
      assert %{privacy_tier: [_]} = errors_on(changeset)
    end

    test "defaults privacy_tier to :strategic" do
      changeset = Event.changeset(%Event{}, %{})
      refute Ecto.Changeset.get_change(changeset, :privacy_tier)
      assert %Event{privacy_tier: :strategic} = changeset.data
    end

    test "can be inserted into the database" do
      user = user_fixture()

      {:ok, event} =
        %Event{}
        |> Event.changeset(%{
          user_id: user.id,
          title: "Lunch Meeting",
          start_time: ~U[2026-03-07 12:00:00Z],
          end_time: ~U[2026-03-07 13:00:00Z],
          location: "Cafe",
          privacy_tier: :shared
        })
        |> Repo.insert()

      assert event.id
      assert event.title == "Lunch Meeting"
      assert event.privacy_tier == :shared
      assert event.user_id == user.id
    end
  end
end
