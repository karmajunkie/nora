defmodule Nora.Repo.Migrations.AddReplyTrackingToEmails do
  use Ecto.Migration

  def change do
    alter table(:emails) do
      add :thread_id, :string
      add :direction, :string, default: "inbound"
      add :nudge_sent_at, :utc_datetime
    end

    create index(:emails, [:thread_id])
    create index(:emails, [:direction])
  end
end
