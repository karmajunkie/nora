defmodule Nora.Repo.Migrations.CreateEmails do
  use Ecto.Migration

  def change do
    create table(:emails) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :gmail_id, :string, null: false
      add :from, :string, null: false
      add :to, :string
      add :subject, :string
      add :snippet, :string
      add :tier, :string
      add :action_items, :map, default: %{}
      add :needs_reply, :boolean, default: false
      add :last_reply_at, :utc_datetime
      add :processed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:emails, [:user_id])
    create unique_index(:emails, [:user_id, :gmail_id])
    create index(:emails, [:tier])
    create index(:emails, [:needs_reply])
  end
end
