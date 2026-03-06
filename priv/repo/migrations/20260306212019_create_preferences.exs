defmodule Nora.Repo.Migrations.CreatePreferences do
  use Ecto.Migration

  def change do
    create table(:preferences) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :category, :string, null: false
      add :key, :string, null: false
      add :value, :string, null: false
      add :confidence, :float, null: false, default: 1.0

      timestamps(type: :utc_datetime)
    end

    create index(:preferences, [:user_id])
    create unique_index(:preferences, [:user_id, :category, :key])
  end
end
