defmodule Nora.Repo.Migrations.CreateFamilyTables do
  use Ecto.Migration

  def change do
    create table(:family_members) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :name, :string, null: false
      add :relationship, :string, null: false
      add :school, :string
      add :grade, :string
      add :dietary_constraints, :string, default: "[]"
      add :notes, :string
      add :privacy_tier, :string, default: "shared", null: false

      timestamps(type: :utc_datetime)
    end

    create index(:family_members, [:user_id])

    create table(:family_activities) do
      add :member_id, references(:family_members, on_delete: :delete_all), null: false
      add :name, :string, null: false
      add :day_of_week, :string, null: false
      add :start_time, :time, null: false
      add :end_time, :time, null: false
      add :location, :string
      add :recurrence, :string, default: "weekly"
      add :notes, :string

      timestamps(type: :utc_datetime)
    end

    create index(:family_activities, [:member_id])
  end
end
