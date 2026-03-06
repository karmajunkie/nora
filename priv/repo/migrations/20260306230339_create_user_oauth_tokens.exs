defmodule Nora.Repo.Migrations.CreateUserOauthTokens do
  use Ecto.Migration

  def change do
    create table(:user_oauth_tokens) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :provider, :string, null: false
      add :access_token, :binary, null: false
      add :refresh_token, :binary
      add :token_type, :string, default: "Bearer"
      add :expires_at, :utc_datetime
      add :scopes, :string

      timestamps(type: :utc_datetime)
    end

    create unique_index(:user_oauth_tokens, [:user_id, :provider])
    create index(:user_oauth_tokens, [:user_id])
  end
end
