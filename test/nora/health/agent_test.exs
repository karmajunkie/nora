defmodule Nora.Health.AgentTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Health
  alias Nora.Health.Agent, as: HealthAgent

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "add_record/2" do
    test "adds a health record", %{user: user} do
      attrs = %{
        record_type: "appointment",
        description: "Annual physical",
        provider: "Dr. Smith"
      }

      assert {:ok, record} = HealthAgent.add_record(user.id, attrs)
      assert record.user_id == user.id
      assert record.description == "Annual physical"
      assert record.privacy_tier == :private
    end

    test "returns error for invalid attrs", %{user: user} do
      assert {:error, %Ecto.Changeset{}} = HealthAgent.add_record(user.id, %{})
    end
  end

  describe "list_records/1" do
    test "lists records for a user", %{user: user} do
      {:ok, _} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "medication",
          description: "Aspirin"
        })

      assert {:ok, records} = HealthAgent.list_records(user.id)
      assert length(records) == 1
    end
  end

  describe "get_record/1" do
    test "gets a record by id", %{user: user} do
      {:ok, record} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "appointment",
          description: "Dentist"
        })

      assert {:ok, fetched} = HealthAgent.get_record(record.id)
      assert fetched.id == record.id
    end

    test "returns error for nonexistent record" do
      assert {:error, :not_found} = HealthAgent.get_record(999_999)
    end
  end

  describe "update_record/2" do
    test "updates a record", %{user: user} do
      {:ok, record} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "appointment",
          description: "Eye exam"
        })

      assert {:ok, updated} = HealthAgent.update_record(record.id, %{provider: "Dr. Eye"})
      assert updated.provider == "Dr. Eye"
    end

    test "returns error for nonexistent record" do
      assert {:error, :not_found} = HealthAgent.update_record(999_999, %{provider: "X"})
    end
  end

  describe "delete_record/1" do
    test "deletes a record", %{user: user} do
      {:ok, record} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "preventive",
          description: "Flu shot"
        })

      assert {:ok, _} = HealthAgent.delete_record(record.id)
      assert {:error, :not_found} = HealthAgent.get_record(record.id)
    end
  end

  describe "propose_calendar_event/2" do
    test "proposes an appointment on the shared calendar", %{user: user} do
      stub(Nora.Channels.MockSMS, :send_message, fn _to, _body, _opts ->
        {:ok, %{sid: "SM_stub"}}
      end)

      {:ok, record} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "appointment",
          description: "Dentist appointment",
          next_date: ~D[2026-06-15],
          privacy_tier: :strategic
        })

      assert {:ok, approval} = HealthAgent.propose_calendar_event(user.id, record.id)
      assert approval.agent == "health"
      assert approval.action_type == "create_event"
      # The payload should show "appointment" not the actual description
      assert approval.payload["title"] == "appointment"
    end
  end
end
