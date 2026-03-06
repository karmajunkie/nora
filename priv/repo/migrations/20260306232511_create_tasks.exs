defmodule Nora.Repo.Migrations.CreateTasks do
  use Ecto.Migration

  def change do
    create table(:tasks) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :source, :string, null: false
      add :external_id, :string
      add :title, :string, null: false
      add :description, :string
      add :priority, :integer, default: 4
      add :due_date, :date
      add :status, :string, null: false, default: "pending"
      add :assigned_to, references(:users, on_delete: :nilify_all)
      add :delegated_by, references(:users, on_delete: :nilify_all)
      add :privacy_tier, :string, null: false, default: "private"
      add :synced_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:tasks, [:user_id])
    create index(:tasks, [:status])
    create index(:tasks, [:due_date])
    create index(:tasks, [:source])
    create unique_index(:tasks, [:source, :external_id])
  end
end
