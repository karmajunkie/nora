defmodule Nora.Routines.HabitCheckInWorkerTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Routines
  alias Nora.Routines.HabitCheckInWorker

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "perform/1" do
    test "sends check-in prompt for active habits", %{user: user} do
      {:ok, _} =
        Routines.create_habit(%{
          user_id: user.id,
          name: "Daily walk",
          goal_frequency: "5x/week"
        })

      Nora.Channels.MockSMS
      |> expect(:send_message, fn phone, body, _opts ->
        assert phone == user.phone_number
        assert body =~ "Daily walk"
        assert body =~ "Reply Y/N"
        {:ok, %{sid: "SM123"}}
      end)

      assert :ok = HabitCheckInWorker.perform(%Oban.Job{args: %{}})
    end

    test "increments backoff after sending check-in", %{user: user} do
      {:ok, habit} =
        Routines.create_habit(%{
          user_id: user.id,
          name: "Walk",
          goal_frequency: "daily"
        })

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _phone, _body, _opts ->
        {:ok, %{sid: "SM123"}}
      end)

      assert :ok = HabitCheckInWorker.perform(%Oban.Job{args: %{}})

      updated = Routines.get_habit(habit.id)
      assert updated.backoff_count == 1
    end

    test "sends backoff message when backoff threshold reached", %{user: user} do
      {:ok, _} =
        Routines.create_habit(%{
          user_id: user.id,
          name: "Walk",
          goal_frequency: "daily",
          backoff_count: 5
        })

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _phone, body, _opts ->
        assert body =~ "pause reminders"
        assert body =~ "Reply YES"
        {:ok, %{sid: "SM123"}}
      end)

      assert :ok = HabitCheckInWorker.perform(%Oban.Job{args: %{}})
    end

    test "does not send for inactive habits", %{user: user} do
      {:ok, _} =
        Routines.create_habit(%{
          user_id: user.id,
          name: "Walk",
          goal_frequency: "daily",
          active: false
        })

      # No SMS expected
      assert :ok = HabitCheckInWorker.perform(%Oban.Job{args: %{}})
    end
  end
end
