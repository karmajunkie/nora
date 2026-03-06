defmodule Nora.Repo.Migrations.CreateEvents do
  use Ecto.Migration

  def change do
    create table(:events) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :google_id, :string
      add :title, :string, null: false
      add :start_time, :utc_datetime, null: false
      add :end_time, :utc_datetime, null: false
      add :location, :string
      add :attendees, :string, default: "[]"
      add :recurrence, :string
      add :privacy_tier, :string, default: "strategic", null: false
      add :synced_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:events, [:user_id])
    create index(:events, [:user_id, :start_time, :end_time])
    create unique_index(:events, [:google_id], where: "google_id IS NOT NULL")
  end
end
