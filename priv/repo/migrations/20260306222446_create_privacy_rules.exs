defmodule Nora.Repo.Migrations.CreatePrivacyRules do
  use Ecto.Migration

  def change do
    create table(:privacy_rules) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :data_type, :string, null: false
      add :tier, :string, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:privacy_rules, [:user_id, :data_type])
    create index(:privacy_rules, [:user_id])
  end
end
