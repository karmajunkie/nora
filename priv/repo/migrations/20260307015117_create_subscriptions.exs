defmodule Nora.Repo.Migrations.CreateSubscriptions do
  use Ecto.Migration

  def change do
    create table(:subscriptions) do
      add :detected_in_user_id, references(:users, on_delete: :delete_all), null: false
      add :service_name, :string, null: false
      add :amount, :decimal, null: false
      add :frequency, :string, null: false, default: "monthly"
      add :last_charged_date, :date
      add :next_renewal_date, :date
      add :price_history, :text, default: "[]"

      timestamps(type: :utc_datetime)
    end

    create index(:subscriptions, [:detected_in_user_id])
    create unique_index(:subscriptions, [:service_name, :detected_in_user_id])
  end
end
