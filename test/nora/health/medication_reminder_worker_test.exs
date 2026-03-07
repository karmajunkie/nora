defmodule Nora.Health.MedicationReminderWorkerTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Health
  alias Nora.Health.MedicationReminderWorker

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "perform/1" do
    test "sends SMS for medications with reminder_config", %{user: user} do
      config = Jason.encode!(%{"time" => "08:00", "timezone" => "US/Eastern"})

      {:ok, _} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "medication",
          description: "Blood pressure pill",
          reminder_config: config
        })

      Nora.Channels.MockSMS
      |> expect(:send_message, fn phone, body, _opts ->
        assert phone == user.phone_number
        assert body =~ "Blood pressure pill"
        {:ok, %{sid: "SM789"}}
      end)

      assert :ok = MedicationReminderWorker.perform(%Oban.Job{args: %{}})
    end

    test "skips medications without reminder_config", %{user: user} do
      {:ok, _} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "medication",
          description: "No reminder med"
        })

      # No SMS expected

      assert :ok = MedicationReminderWorker.perform(%Oban.Job{args: %{}})
    end
  end
end
