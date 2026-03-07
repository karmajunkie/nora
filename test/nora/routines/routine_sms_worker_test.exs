defmodule Nora.Routines.RoutineSmsWorkerTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Routines
  alias Nora.Routines.RoutineSmsWorker

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "perform/1" do
    test "sends routine checklist via SMS to assigned users", %{user: user} do
      {:ok, _} =
        Routines.create_routine(%{
          name: "Morning Routine",
          schedule: "0 7 * * 1-5",
          checklist_items: Jason.encode!(["Pack lunches", "Check backpacks"]),
          assigned_user_ids: Jason.encode!([user.id])
        })

      Nora.Channels.MockSMS
      |> expect(:send_message, fn phone, body, _opts ->
        assert phone == user.phone_number
        assert body =~ "Morning Routine"
        assert body =~ "Pack lunches"
        assert body =~ "Check backpacks"
        {:ok, %{sid: "SM123"}}
      end)

      assert :ok = RoutineSmsWorker.perform(%Oban.Job{args: %{}})
    end

    test "does not send for inactive routines", %{user: _user} do
      {:ok, _} =
        Routines.create_routine(%{
          name: "Inactive",
          schedule: "0 7 * * *",
          active: false
        })

      # No SMS expected
      assert :ok = RoutineSmsWorker.perform(%Oban.Job{args: %{}})
    end

    test "sends to all users when no specific users assigned", %{user: user} do
      {:ok, _} =
        Routines.create_routine(%{
          name: "Everyone Routine",
          schedule: "0 7 * * *",
          checklist_items: Jason.encode!(["Do the thing"])
        })

      Nora.Channels.MockSMS
      |> expect(:send_message, fn phone, body, _opts ->
        assert phone == user.phone_number
        assert body =~ "Everyone Routine"
        {:ok, %{sid: "SM123"}}
      end)

      assert :ok = RoutineSmsWorker.perform(%Oban.Job{args: %{}})
    end
  end
end
