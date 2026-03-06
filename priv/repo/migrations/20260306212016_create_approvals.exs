defmodule Nora.Repo.Migrations.CreateApprovals do
  use Ecto.Migration

  def change do
    create table(:approvals) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :agent, :string, null: false
      add :action_type, :string, null: false
      add :payload, :map, null: false
      add :status, :string, null: false
      add :delegated_to, references(:users, on_delete: :nilify_all)
      add :responded_at, :utc_datetime
      add :expires_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:approvals, [:user_id])
    create index(:approvals, [:status])
    create index(:approvals, [:delegated_to])
  end
end
