defmodule Nora.Repo.Migrations.CreateHomeMessages do
  use Ecto.Migration

  def change do
    create table(:home_messages) do
      add :user_id, references(:users, on_delete: :delete_all)
      add :content, :text, null: false
      add :posted_at, :utc_datetime, null: false
      add :expires_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:home_messages, [:user_id])
    create index(:home_messages, [:posted_at])
    create index(:home_messages, [:expires_at])
  end
end
