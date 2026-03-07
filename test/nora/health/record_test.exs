defmodule Nora.Health.RecordTest do
  use Nora.DataCase

  alias Nora.Health.Record

  import Nora.AccountsFixtures

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "changeset/2" do
    test "valid with required fields", %{user: user} do
      attrs = %{
        user_id: user.id,
        record_type: "appointment",
        description: "Annual physical exam"
      }

      changeset = Record.changeset(%Record{}, attrs)
      assert changeset.valid?
    end

    test "valid with all fields", %{user: user} do
      attrs = %{
        user_id: user.id,
        record_type: "medication",
        description: "Blood pressure medication",
        provider: "Dr. Smith",
        last_date: ~D[2026-01-15],
        next_date: ~D[2026-04-15],
        frequency_days: 90,
        reminder_config: Jason.encode!(%{"time" => "08:00", "timezone" => "US/Eastern"}),
        privacy_tier: :private
      }

      changeset = Record.changeset(%Record{}, attrs)
      assert changeset.valid?
    end

    test "invalid without required fields" do
      changeset = Record.changeset(%Record{}, %{})
      refute changeset.valid?
      assert %{user_id: _, record_type: _, description: _} = errors_on(changeset)
    end

    test "invalid with bad record_type", %{user: user} do
      attrs = %{
        user_id: user.id,
        record_type: "surgery",
        description: "Knee surgery"
      }

      changeset = Record.changeset(%Record{}, attrs)
      refute changeset.valid?
      assert %{record_type: _} = errors_on(changeset)
    end

    test "invalid with negative frequency_days", %{user: user} do
      attrs = %{
        user_id: user.id,
        record_type: "preventive",
        description: "Dentist checkup",
        frequency_days: -1
      }

      changeset = Record.changeset(%Record{}, attrs)
      refute changeset.valid?
      assert %{frequency_days: _} = errors_on(changeset)
    end

    test "defaults privacy_tier to private", %{user: user} do
      attrs = %{
        user_id: user.id,
        record_type: "appointment",
        description: "Eye exam"
      }

      changeset = Record.changeset(%Record{}, attrs)
      assert Ecto.Changeset.get_field(changeset, :privacy_tier) == :private
    end
  end
end
