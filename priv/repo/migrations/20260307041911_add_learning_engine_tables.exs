defmodule Nora.Repo.Migrations.AddLearningEngineTables do
  use Ecto.Migration

  def change do
    # Add source and deleted_at to existing preferences table
    alter table(:preferences) do
      add :source, :string, null: false, default: "explicit"
      add :deleted_at, :utc_datetime
    end

    # Learning events track signals that inform preference learning
    create table(:learning_events) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :event_type, :string, null: false
      add :domain, :string, null: false
      add :payload, :string, null: false, default: "{}"
      add :source_id, :integer
      add :source_type, :string

      timestamps(type: :utc_datetime)
    end

    create index(:learning_events, [:user_id])
    create index(:learning_events, [:event_type])
    create index(:learning_events, [:domain])
    create index(:learning_events, [:inserted_at])
  end
end
