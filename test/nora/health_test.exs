defmodule Nora.HealthTest do
  use Nora.DataCase

  alias Nora.Health
  alias Nora.Health.Record

  import Nora.AccountsFixtures

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "create_record/1" do
    test "creates a health record with valid attrs", %{user: user} do
      attrs = %{
        user_id: user.id,
        record_type: "appointment",
        description: "Annual physical",
        provider: "Dr. Jones",
        next_date: ~D[2026-06-15]
      }

      assert {:ok, %Record{} = record} = Health.create_record(attrs)
      assert record.user_id == user.id
      assert record.record_type == "appointment"
      assert record.description == "Annual physical"
      assert record.provider == "Dr. Jones"
      assert record.privacy_tier == :private
    end

    test "fails with invalid attrs" do
      assert {:error, %Ecto.Changeset{}} = Health.create_record(%{})
    end
  end

  describe "get_record/1" do
    test "returns a record by id", %{user: user} do
      {:ok, record} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "medication",
          description: "Aspirin"
        })

      assert Health.get_record(record.id) == record
    end

    test "returns nil for nonexistent id" do
      assert Health.get_record(999_999) == nil
    end
  end

  describe "update_record/2" do
    test "updates a record", %{user: user} do
      {:ok, record} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "appointment",
          description: "Dentist"
        })

      assert {:ok, updated} = Health.update_record(record, %{provider: "Dr. White"})
      assert updated.provider == "Dr. White"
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

      assert {:ok, _} = Health.delete_record(record)
      assert Health.get_record(record.id) == nil
    end
  end

  describe "list_records/1" do
    test "lists records for a user", %{user: user} do
      {:ok, _r1} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "appointment",
          description: "Eye exam",
          next_date: ~D[2026-06-01]
        })

      {:ok, _r2} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "medication",
          description: "Vitamin D",
          next_date: ~D[2026-05-01]
        })

      records = Health.list_records(user.id)
      assert length(records) == 2
      # Ordered by next_date ascending
      assert hd(records).description == "Vitamin D"
    end

    test "does not return records from other users", %{user: user} do
      other_user = user_fixture()

      {:ok, _} =
        Health.create_record(%{
          user_id: other_user.id,
          record_type: "appointment",
          description: "Other user appointment"
        })

      assert Health.list_records(user.id) == []
    end
  end

  describe "list_records_by_type/2" do
    test "filters by record type", %{user: user} do
      {:ok, _} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "appointment",
          description: "Physical"
        })

      {:ok, _} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "medication",
          description: "Aspirin"
        })

      appointments = Health.list_records_by_type(user.id, "appointment")
      assert length(appointments) == 1
      assert hd(appointments).description == "Physical"
    end
  end

  describe "records_due_soon/1" do
    test "returns records with next_date within range", %{user: user} do
      today = Date.utc_today()

      {:ok, _soon} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "preventive",
          description: "Dentist checkup",
          next_date: Date.add(today, 5)
        })

      {:ok, _far} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "preventive",
          description: "Far away checkup",
          next_date: Date.add(today, 60)
        })

      records = Health.records_due_soon(30)
      assert length(records) == 1
      assert hd(records).description == "Dentist checkup"
    end

    test "excludes medication records", %{user: user} do
      today = Date.utc_today()

      {:ok, _} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "medication",
          description: "Daily pill",
          next_date: Date.add(today, 3)
        })

      records = Health.records_due_soon(30)
      assert records == []
    end
  end

  describe "medications_needing_reminder/0" do
    test "returns medications with reminder_config", %{user: user} do
      config = Jason.encode!(%{"time" => "08:00", "timezone" => "US/Eastern"})

      {:ok, _} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "medication",
          description: "Blood pressure med",
          reminder_config: config
        })

      {:ok, _} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "medication",
          description: "No reminder med"
        })

      meds = Health.medications_needing_reminder()
      assert length(meds) == 1
      assert hd(meds).description == "Blood pressure med"
    end
  end

  describe "refills_due_soon/1" do
    test "returns medication records with upcoming next_date", %{user: user} do
      today = Date.utc_today()

      {:ok, _} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "medication",
          description: "Refill needed",
          next_date: Date.add(today, 5),
          frequency_days: 30
        })

      {:ok, _} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "medication",
          description: "Not due yet",
          next_date: Date.add(today, 45),
          frequency_days: 30
        })

      refills = Health.refills_due_soon(14)
      assert length(refills) == 1
      assert hd(refills).description == "Refill needed"
    end
  end

  describe "advance_dates/1" do
    test "advances dates using frequency_days", %{user: user} do
      {:ok, record} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "preventive",
          description: "Dentist",
          last_date: ~D[2025-06-15],
          next_date: ~D[2026-06-15],
          frequency_days: 365
        })

      assert {:ok, updated} = Health.advance_dates(record)
      assert updated.last_date == ~D[2026-06-15]
      assert updated.next_date == ~D[2027-06-15]
    end

    test "clears next_date when no frequency_days", %{user: user} do
      {:ok, record} =
        Health.create_record(%{
          user_id: user.id,
          record_type: "appointment",
          description: "One-time visit",
          next_date: ~D[2026-06-15]
        })

      assert {:ok, updated} = Health.advance_dates(record)
      assert updated.last_date == ~D[2026-06-15]
      assert updated.next_date == nil
    end
  end
end
