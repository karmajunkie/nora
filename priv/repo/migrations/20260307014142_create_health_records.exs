defmodule Nora.Repo.Migrations.CreateHealthRecords do
  use Ecto.Migration

  def change do
    create table(:health_records) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :family_member_id, references(:family_members, on_delete: :nilify_all)
      add :record_type, :string, null: false
      add :description, :string, null: false
      add :provider, :string
      add :last_date, :date
      add :next_date, :date
      add :frequency_days, :integer
      add :reminder_config, :string
      add :privacy_tier, :string, default: "private", null: false

      timestamps(type: :utc_datetime)
    end

    create index(:health_records, [:user_id])
    create index(:health_records, [:family_member_id])
    create index(:health_records, [:record_type])
    create index(:health_records, [:next_date])
  end
end
