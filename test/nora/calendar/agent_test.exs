defmodule Nora.Calendar.AgentTest do
  use Nora.DataCase

  alias Nora.Calendar
  alias Nora.Calendar.Agent, as: CalendarAgent

  import Nora.AccountsFixtures

  setup do
    user = user_fixture()
    other_user = user_fixture()

    # The agent is already started in the application supervision tree
    {:ok, user: user, other_user: other_user}
  end

  describe "query_events/2" do
    test "returns events within the date range for the given user", %{user: user} do
      {:ok, _} =
        create_event(user, %{
          title: "Standup",
          start_time: ~U[2026-03-07 09:00:00Z],
          end_time: ~U[2026-03-07 09:30:00Z]
        })

      {:ok, events} =
        CalendarAgent.query_events(user.id, {~U[2026-03-07 00:00:00Z], ~U[2026-03-08 00:00:00Z]})

      assert length(events) == 1
      assert hd(events).title == "Standup"
    end

    test "returns empty list when no events exist for date range", %{user: user} do
      {:ok, events} =
        CalendarAgent.query_events(user.id, {~U[2026-03-07 00:00:00Z], ~U[2026-03-08 00:00:00Z]})

      assert events == []
    end
  end

  describe "detect_conflicts/3" do
    test "detects overlapping events via the agent", %{user: user} do
      {:ok, _} =
        create_event(user, %{
          title: "Lunch",
          start_time: ~U[2026-03-07 12:00:00Z],
          end_time: ~U[2026-03-07 13:00:00Z]
        })

      {:ok, conflicts} =
        CalendarAgent.detect_conflicts(
          user.id,
          ~U[2026-03-07 12:30:00Z],
          ~U[2026-03-07 13:30:00Z]
        )

      assert length(conflicts) == 1
      assert hd(conflicts).title == "Lunch"
    end

    test "detects cross-user conflicts via the agent", %{user: user, other_user: other_user} do
      {:ok, _} =
        create_event(other_user, %{
          title: "Partner Call",
          start_time: ~U[2026-03-07 14:00:00Z],
          end_time: ~U[2026-03-07 15:00:00Z]
        })

      {:ok, conflicts} =
        CalendarAgent.detect_conflicts(
          [user.id, other_user.id],
          ~U[2026-03-07 14:30:00Z],
          ~U[2026-03-07 15:30:00Z]
        )

      assert length(conflicts) == 1
      assert hd(conflicts).title == "Partner Call"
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
