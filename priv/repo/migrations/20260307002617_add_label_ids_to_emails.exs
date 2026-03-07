defmodule Nora.Repo.Migrations.AddLabelIdsToEmails do
  use Ecto.Migration

  def change do
    alter table(:emails) do
      add :label_ids, :string
    end
  end
end
