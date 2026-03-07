defmodule Nora.Repo.Migrations.CreateBills do
  use Ecto.Migration

  def change do
    create table(:bills) do
      add :detected_in_user_id, references(:users, on_delete: :delete_all), null: false
      add :source_email_id, references(:emails, on_delete: :nilify_all)
      add :payee, :string, null: false
      add :amount, :decimal, null: false
      add :due_date, :date
      add :status, :string, null: false, default: "pending"
      add :privacy_tier, :string, null: false, default: "shared"

      timestamps(type: :utc_datetime)
    end

    create index(:bills, [:detected_in_user_id])
    create index(:bills, [:status])
    create index(:bills, [:due_date])
  end
end
