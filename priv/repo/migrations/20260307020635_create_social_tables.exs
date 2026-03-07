defmodule Nora.Repo.Migrations.CreateSocialTables do
  use Ecto.Migration

  def change do
    create table(:contacts) do
      add :name, :string, null: false
      add :relationship, :string
      add :birthday, :date
      add :anniversary, :date
      add :dietary_preferences, :string
      add :notes, :text
      add :reminder_advance_days, :integer, default: 7
      add :privacy_tier, :string, default: "shared"

      timestamps(type: :utc_datetime)
    end

    create index(:contacts, [:birthday])

    create table(:gifts) do
      add :contact_id, references(:contacts, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :nilify_all)
      add :occasion, :string
      add :date, :date
      add :description, :string
      add :well_received, :boolean
      add :notes, :text
      add :privacy_tier, :string, default: "private"

      timestamps(type: :utc_datetime)
    end

    create index(:gifts, [:contact_id])
    create index(:gifts, [:user_id])

    create table(:rsvps) do
      add :user_id, references(:users, on_delete: :nilify_all)
      add :source_email_id, references(:emails, on_delete: :nilify_all)
      add :event_name, :string, null: false
      add :host, :string
      add :date, :date
      add :deadline, :date
      add :status, :string, default: "pending"
      add :notes, :text
      add :privacy_tier, :string, default: "shared"

      timestamps(type: :utc_datetime)
    end

    create index(:rsvps, [:user_id])
    create index(:rsvps, [:deadline])
    create index(:rsvps, [:status])
  end
end
