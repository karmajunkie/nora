defmodule Nora.Repo.Migrations.CreateGroceryItems do
  use Ecto.Migration

  def change do
    create table(:grocery_items) do
      add :meal_id, references(:meals, on_delete: :delete_all)
      add :ingredient, :string, null: false
      add :quantity, :string
      add :unit, :string
      add :checked, :boolean, default: false, null: false
      add :is_staple, :boolean, default: false, null: false
      add :store, :string

      timestamps(type: :utc_datetime)
    end

    create index(:grocery_items, [:meal_id])
    create index(:grocery_items, [:is_staple])
  end
end
