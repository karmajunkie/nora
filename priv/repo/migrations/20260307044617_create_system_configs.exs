defmodule Nora.Repo.Migrations.CreateSystemConfigs do
  use Ecto.Migration

  def change do
    create table(:system_configs) do
      add :key, :string, null: false
      add :value, :text
      add :encrypted, :boolean, default: false, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:system_configs, [:key])
  end
end
