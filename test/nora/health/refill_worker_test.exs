defmodule Nora.Health.RefillWorkerTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Health
  alias Nora.Health.RefillWorker

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "perform/1" do
    test "sends refill reminder and creates LifeAdmin item", %{user: user} do
      today = Date.utc_today()

      {:ok, _} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "medication",
          description: "Metformin",
          next_date: Date.add(today, 5),
          frequency_days: 30
        })

      Nora.Channels.MockSMS
      |> expect(:send_message, fn phone, body, _opts ->
        assert phone == user.phone_number
        assert body =~ "Metformin"
        assert body =~ "refill"
        {:ok, %{sid: "SM101"}}
      end)

      assert :ok = RefillWorker.perform(%Oban.Job{args: %{}})

      items = Nora.LifeAdmin.list_active_items(assigned_user_id: user.id)
      assert Enum.any?(items, fn i -> i.description =~ "Metformin" end)
    end

    test "skips medications not due for refill", %{user: user} do
      today = Date.utc_today()

      {:ok, _} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "medication",
          description: "Not due yet",
          next_date: Date.add(today, 45),
          frequency_days: 30
        })

      # No SMS expected

      assert :ok = RefillWorker.perform(%Oban.Job{args: %{}})
    end
  end
end
