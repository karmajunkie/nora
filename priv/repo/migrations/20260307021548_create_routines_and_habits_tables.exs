defmodule Nora.Repo.Migrations.CreateRoutinesAndHabitsTables do
  use Ecto.Migration

  def change do
    create table(:routines) do
      add :name, :string, null: false
      add :schedule, :string, null: false
      add :checklist_items, :string, default: "[]"
      add :assigned_user_ids, :string, default: "[]"
      add :active, :boolean, default: true, null: false

      timestamps(type: :utc_datetime)
    end

    create table(:habits) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :name, :string, null: false
      add :goal_frequency, :string, null: false
      add :current_streak, :integer, default: 0, null: false
      add :best_streak, :integer, default: 0, null: false
      add :active, :boolean, default: true, null: false
      add :backoff_count, :integer, default: 0, null: false
      add :privacy_tier, :string, default: "private", null: false

      timestamps(type: :utc_datetime)
    end

    create index(:habits, [:user_id])

    create table(:habit_entries) do
      add :habit_id, references(:habits, on_delete: :delete_all), null: false
      add :date, :date, null: false
      add :completed, :boolean, default: false, null: false
      add :notes, :string

      timestamps(type: :utc_datetime)
    end

    create index(:habit_entries, [:habit_id])
    create unique_index(:habit_entries, [:habit_id, :date])
  end
end
