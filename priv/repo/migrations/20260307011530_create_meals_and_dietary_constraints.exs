defmodule Nora.Repo.Migrations.CreateMealsAndDietaryConstraints do
  use Ecto.Migration

  def change do
    create table(:meals) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :date, :date, null: false
      add :meal_type, :string, null: false
      add :recipe_name, :string, null: false
      add :description, :string
      add :servings, :integer, default: 4
      add :notes, :string
      add :rating, :integer

      timestamps(type: :utc_datetime)
    end

    create index(:meals, [:user_id])
    create index(:meals, [:date])
    create unique_index(:meals, [:date, :meal_type])

    create table(:dietary_constraints) do
      add :user_id, references(:users, on_delete: :delete_all)
      add :family_member_id, references(:family_members, on_delete: :delete_all)
      add :constraint_type, :string, null: false
      add :description, :string, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:dietary_constraints, [:user_id])
    create index(:dietary_constraints, [:family_member_id])
  end
end
