defmodule Nora.Repo.Migrations.CreateLifeAdminItems do
  use Ecto.Migration

  def change do
    create table(:life_admin_items) do
      add :source_agent, :string, null: false
      add :description, :string, null: false
      add :deadline, :utc_datetime
      add :assigned_user_id, references(:users, on_delete: :nilify_all)
      add :status, :string, null: false, default: "pending"
      add :escalation_rules, :string
      add :completed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:life_admin_items, [:assigned_user_id])
    create index(:life_admin_items, [:status])
    create index(:life_admin_items, [:deadline])
  end
end
