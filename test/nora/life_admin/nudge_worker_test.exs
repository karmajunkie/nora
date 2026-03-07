defmodule Nora.LifeAdmin.NudgeWorkerTest do
  use Nora.DataCase
  use Oban.Testing, repo: Nora.Repo

  import Mox
  import Nora.AccountsFixtures

  alias Nora.LifeAdmin
  alias Nora.LifeAdmin.NudgeWorker

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  # ── should_nudge?/2 ─────────────────────────────────────

  describe "should_nudge?/2" do
    test "returns false when more than 7 days out", %{user: user} do
      deadline = DateTime.add(DateTime.utc_now(:second), 8, :day)

      {:ok, item} =
        LifeAdmin.add_item(%{
          source_agent: "email",
          description: "Far out",
          deadline: deadline,
          assigned_user_id: user.id
        })

      refute NudgeWorker.should_nudge?(item, DateTime.utc_now(:second))
    end

    test "returns true when 3-7 days out with no prior nudge", %{user: user} do
      deadline = DateTime.add(DateTime.utc_now(:second), 5, :day)

      {:ok, item} =
        LifeAdmin.add_item(%{
          source_agent: "email",
          description: "Medium",
          deadline: deadline,
          assigned_user_id: user.id
        })

      assert NudgeWorker.should_nudge?(item, DateTime.utc_now(:second))
    end

    test "returns false when 3-7 days out but nudged recently", %{user: user} do
      now = DateTime.utc_now(:second)
      deadline = DateTime.add(now, 5, :day)
      recent = DateTime.add(now, -12, :hour)

      rules = Jason.encode!(%{"last_nudge_at" => DateTime.to_iso8601(recent)})

      {:ok, item} =
        LifeAdmin.add_item(%{
          source_agent: "email",
          description: "Medium recent",
          deadline: deadline,
          assigned_user_id: user.id,
          escalation_rules: rules
        })

      refute NudgeWorker.should_nudge?(item, now)
    end

    test "returns true when 1-3 days out with no prior nudge", %{user: user} do
      deadline = DateTime.add(DateTime.utc_now(:second), 2, :day)

      {:ok, item} =
        LifeAdmin.add_item(%{
          source_agent: "email",
          description: "Soon",
          deadline: deadline,
          assigned_user_id: user.id
        })

      assert NudgeWorker.should_nudge?(item, DateTime.utc_now(:second))
    end

    test "returns true when less than 1 day out with no prior nudge", %{user: user} do
      deadline = DateTime.add(DateTime.utc_now(:second), 12, :hour)

      {:ok, item} =
        LifeAdmin.add_item(%{
          source_agent: "email",
          description: "Urgent",
          deadline: deadline,
          assigned_user_id: user.id
        })

      assert NudgeWorker.should_nudge?(item, DateTime.utc_now(:second))
    end

    test "returns false when deadline is past", %{user: user} do
      deadline = DateTime.add(DateTime.utc_now(:second), -1, :hour)

      {:ok, item} =
        LifeAdmin.add_item(%{
          source_agent: "email",
          description: "Past",
          deadline: deadline,
          assigned_user_id: user.id
        })

      refute NudgeWorker.should_nudge?(item, DateTime.utc_now(:second))
    end
  end

  # ── perform/1 ───────────────────────────────────────────

  describe "perform/1" do
    test "sends nudge for item approaching deadline", %{user: user} do
      deadline = DateTime.add(DateTime.utc_now(:second), 2, :day)

      LifeAdmin.add_item(%{
        source_agent: "email",
        description: "Reply to school",
        deadline: deadline,
        assigned_user_id: user.id
      })

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, body, _opts ->
        assert body =~ "Reply to school"
        {:ok, %{sid: "test"}}
      end)

      assert :ok = perform_job(NudgeWorker, %{})
    end

    test "does not send nudge for items too far out", %{user: user} do
      deadline = DateTime.add(DateTime.utc_now(:second), 10, :day)

      LifeAdmin.add_item(%{
        source_agent: "email",
        description: "Far away",
        deadline: deadline,
        assigned_user_id: user.id
      })

      # No SMS expectations set — test will fail if send_message is called
      assert :ok = perform_job(NudgeWorker, %{})
    end

    test "does not nudge completed items", %{user: user} do
      deadline = DateTime.add(DateTime.utc_now(:second), 2, :day)

      {:ok, item} =
        LifeAdmin.add_item(%{
          source_agent: "email",
          description: "Done item",
          deadline: deadline,
          assigned_user_id: user.id
        })

      LifeAdmin.complete_item(item)

      assert :ok = perform_job(NudgeWorker, %{})
    end

    test "expires overdue items during run" do
      past = DateTime.add(DateTime.utc_now(:second), -1, :day)

      {:ok, item} =
        LifeAdmin.add_item(%{
          source_agent: "email",
          description: "Overdue",
          deadline: past
        })

      assert :ok = perform_job(NudgeWorker, %{})
      assert LifeAdmin.get_item(item.id).status == "expired"
    end

    test "includes urgency label for items within 24 hours", %{user: user} do
      deadline = DateTime.add(DateTime.utc_now(:second), 12, :hour)

      LifeAdmin.add_item(%{
        source_agent: "health",
        description: "Take medication",
        deadline: deadline,
        assigned_user_id: user.id
      })

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, body, _opts ->
        assert body =~ "[URGENT]"
        assert body =~ "Take medication"
        {:ok, %{sid: "test"}}
      end)

      assert :ok = perform_job(NudgeWorker, %{})
    end

    test "updates last_nudge_at after sending", %{user: user} do
      deadline = DateTime.add(DateTime.utc_now(:second), 2, :day)

      {:ok, item} =
        LifeAdmin.add_item(%{
          source_agent: "email",
          description: "Track nudge",
          deadline: deadline,
          assigned_user_id: user.id
        })

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _to, _body, _opts ->
        {:ok, %{sid: "test"}}
      end)

      assert :ok = perform_job(NudgeWorker, %{})

      updated = LifeAdmin.get_item(item.id)
      assert updated.escalation_rules != nil
      rules = Jason.decode!(updated.escalation_rules)
      assert Map.has_key?(rules, "last_nudge_at")
    end
  end
end
