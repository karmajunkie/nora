defmodule Nora.Health.PreventiveCareWorkerTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Health
  alias Nora.Health.PreventiveCareWorker

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "perform/1" do
    test "sends nudge for preventive care due within 30 days", %{user: user} do
      today = Date.utc_today()

      {:ok, _} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "preventive",
          description: "Dentist visit",
          last_date: Date.add(today, -335),
          next_date: Date.add(today, 5),
          frequency_days: 365
        })

      Nora.Channels.MockSMS
      |> expect(:send_message, fn phone, body, _opts ->
        assert phone == user.phone_number
        assert body =~ "Dentist visit"
        {:ok, %{sid: "SM123"}}
      end)

      assert :ok = PreventiveCareWorker.perform(%Oban.Job{args: %{}})
    end

    test "does not send nudge for records beyond 30 days", %{user: user} do
      today = Date.utc_today()

      {:ok, _} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "preventive",
          description: "Far future checkup",
          next_date: Date.add(today, 60),
          frequency_days: 365
        })

      # No SMS expected — mock not set up

      assert :ok = PreventiveCareWorker.perform(%Oban.Job{args: %{}})
    end

    test "creates LifeAdmin item for upcoming appointments", %{user: user} do
      today = Date.utc_today()

      {:ok, _} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "appointment",
          description: "Eye exam",
          next_date: Date.add(today, 10)
        })

      Nora.Channels.MockSMS
      |> expect(:send_message, fn _phone, _body, _opts ->
        {:ok, %{sid: "SM456"}}
      end)

      assert :ok = PreventiveCareWorker.perform(%Oban.Job{args: %{}})

      items = Nora.LifeAdmin.list_active_items(assigned_user_id: user.id)
      assert items != []
      assert Enum.any?(items, fn i -> i.description =~ "Eye exam" end)
    end
  end
end
