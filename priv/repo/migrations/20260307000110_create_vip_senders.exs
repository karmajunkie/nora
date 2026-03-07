defmodule Nora.Repo.Migrations.CreateVipSenders do
  use Ecto.Migration

  def change do
    create table(:vip_senders) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :email_address, :string, null: false
      add :name, :string
      add :tier_override, :string

      timestamps(type: :utc_datetime)
    end

    create index(:vip_senders, [:user_id])
    create unique_index(:vip_senders, [:user_id, :email_address])
  end
end
