defmodule Nora.Repo.Migrations.CreateConversations do
  use Ecto.Migration

  def change do
    create table(:conversations) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :channel, :string, null: false
      add :direction, :string, null: false
      add :content, :text, null: false
      add :intent, :map

      timestamps(type: :utc_datetime)
    end

    create index(:conversations, [:user_id])
    create index(:conversations, [:channel])
  end
end
