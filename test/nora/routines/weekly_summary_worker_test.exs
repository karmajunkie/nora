defmodule Nora.Routines.WeeklySummaryWorkerTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Routines
  alias Nora.Routines.WeeklySummaryWorker

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "perform/1" do
    test "sends weekly summary with completion rates", %{user: user} do
      {:ok, habit} =
        Routines.create_habit(%{
          user_id: user.id,
          name: "Walking",
          goal_frequency: "3x/week"
        })

      today = Date.utc_today()

      # Complete 3 out of last 7 days
      for offset <- [-6, -4, -2] do
        {:ok, _} =
          Routines.record_habit_entry(habit, %{
            date: Date.add(today, offset),
            completed: true
          })
      end

      Nora.Channels.MockSMS
      |> expect(:send_message, fn phone, body, _opts ->
        assert phone == user.phone_number
        assert body =~ "Weekly habit recap"
        assert body =~ "Walking"
        assert body =~ "/3 days"
        {:ok, %{sid: "SM123"}}
      end)

      assert :ok = WeeklySummaryWorker.perform(%Oban.Job{args: %{}})
    end

    test "does not send for users with no active habits", %{user: user} do
      {:ok, _} =
        Routines.create_habit(%{
          user_id: user.id,
          name: "Walk",
          goal_frequency: "daily",
          active: false
        })

      # No SMS expected
      assert :ok = WeeklySummaryWorker.perform(%Oban.Job{args: %{}})
    end
  end
end
