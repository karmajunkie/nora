defmodule Nora.Accounts.OAuthTokenTest do
  use Nora.DataCase

  alias Nora.Accounts
  alias Nora.Accounts.OAuthToken

  import Nora.AccountsFixtures

  describe "OAuthToken.changeset/2" do
    test "valid changeset with all required fields" do
      user = user_fixture()

      attrs = %{
        user_id: user.id,
        provider: "google",
        access_token: "access_123",
        refresh_token: "refresh_456",
        token_type: "Bearer",
        expires_at: DateTime.add(DateTime.utc_now(), 3600, :second),
        scopes: ["calendar", "gmail.readonly"]
      }

      changeset = OAuthToken.changeset(%OAuthToken{}, attrs)
      assert changeset.valid?
    end

    test "requires user_id, provider, and access_token" do
      changeset = OAuthToken.changeset(%OAuthToken{}, %{})
      assert %{user_id: ["can't be blank"]} = errors_on(changeset)
      assert %{provider: ["can't be blank"]} = errors_on(changeset)
      assert %{access_token: ["can't be blank"]} = errors_on(changeset)
    end

    test "validates provider is a known value" do
      changeset = OAuthToken.changeset(%OAuthToken{}, %{provider: "unknown"})
      assert %{provider: ["is invalid"]} = errors_on(changeset)
    end
  end

  describe "store_oauth_token/3" do
    test "creates a new token for a user + provider" do
      user = user_fixture()

      attrs = %{
        access_token: "access_123",
        refresh_token: "refresh_456",
        token_type: "Bearer",
        expires_at: DateTime.add(DateTime.utc_now(), 3600, :second),
        scopes: ["calendar", "gmail.readonly"]
      }

      assert {:ok, token} = Accounts.store_oauth_token(user.id, :google, attrs)
      assert token.user_id == user.id
      assert token.provider == :google
      assert token.token_type == "Bearer"
      assert token.scopes == ["calendar", "gmail.readonly"]
    end

    test "upserts when storing a token for an existing user + provider" do
      user = user_fixture()
      expires = DateTime.add(DateTime.utc_now(), 3600, :second)

      attrs1 = %{
        access_token: "access_old",
        refresh_token: "refresh_old",
        expires_at: expires,
        scopes: ["calendar"]
      }

      assert {:ok, _token1} = Accounts.store_oauth_token(user.id, :google, attrs1)

      attrs2 = %{
        access_token: "access_new",
        refresh_token: "refresh_new",
        expires_at: DateTime.add(expires, 3600, :second),
        scopes: ["calendar", "gmail.readonly"]
      }

      assert {:ok, token2} = Accounts.store_oauth_token(user.id, :google, attrs2)

      # Should have updated the existing record, not created a new one
      assert Repo.aggregate(OAuthToken, :count) == 1
      assert token2.scopes == ["calendar", "gmail.readonly"]
    end

    test "encrypts access_token and refresh_token at rest" do
      user = user_fixture()

      attrs = %{
        access_token: "plaintext_access_token",
        refresh_token: "plaintext_refresh_token",
        expires_at: DateTime.add(DateTime.utc_now(), 3600, :second),
        scopes: ["calendar"]
      }

      assert {:ok, token} = Accounts.store_oauth_token(user.id, :google, attrs)

      # Read the raw binary from the DB — it should NOT be the plaintext
      raw =
        Repo.one!(
          from(t in "user_oauth_tokens",
            where: t.id == ^token.id,
            select: {t.access_token, t.refresh_token}
          )
        )

      {raw_access, raw_refresh} = raw
      refute raw_access == "plaintext_access_token"
      refute raw_refresh == "plaintext_refresh_token"

      # But when loaded through the schema, they should be decrypted
      loaded = Accounts.get_oauth_token!(user.id, :google)
      assert loaded.access_token == "plaintext_access_token"
      assert loaded.refresh_token == "plaintext_refresh_token"
    end
  end

  describe "get_oauth_token/2" do
    test "returns the token for a user + provider" do
      user = user_fixture()
      expires = DateTime.add(DateTime.utc_now(), 3600, :second)

      {:ok, _} =
        Accounts.store_oauth_token(user.id, :google, %{
          access_token: "access_123",
          refresh_token: "refresh_456",
          expires_at: expires,
          scopes: ["calendar"]
        })

      assert {:ok, token} = Accounts.get_oauth_token(user.id, :google)
      assert token.access_token == "access_123"
      assert token.provider == :google
    end

    test "returns {:error, :not_found} when no token exists" do
      user = user_fixture()
      assert {:error, :not_found} = Accounts.get_oauth_token(user.id, :google)
    end

    test "auto-refreshes expired tokens" do
      user = user_fixture()
      expired_at = DateTime.add(DateTime.utc_now(), -3600, :second)

      {:ok, _} =
        Accounts.store_oauth_token(user.id, :google, %{
          access_token: "old_access",
          refresh_token: "refresh_456",
          expires_at: expired_at,
          scopes: ["calendar"]
        })

      Nora.Accounts.MockOAuthHTTP
      |> Mox.expect(:refresh_token, fn :google, "refresh_456" ->
        {:ok,
         %{
           access_token: "new_access",
           refresh_token: "new_refresh",
           expires_in: 3600,
           token_type: "Bearer"
         }}
      end)

      assert {:ok, token} = Accounts.get_oauth_token(user.id, :google)
      assert token.access_token == "new_access"
      assert token.refresh_token == "new_refresh"

      # Verify the updated token is persisted
      assert {:ok, reloaded} = Accounts.get_oauth_token(user.id, :google)
      assert reloaded.access_token == "new_access"
    end

    test "returns error when refresh fails" do
      user = user_fixture()
      expired_at = DateTime.add(DateTime.utc_now(), -3600, :second)

      {:ok, _} =
        Accounts.store_oauth_token(user.id, :google, %{
          access_token: "old_access",
          refresh_token: "refresh_456",
          expires_at: expired_at,
          scopes: ["calendar"]
        })

      Nora.Accounts.MockOAuthHTTP
      |> Mox.expect(:refresh_token, fn :google, "refresh_456" ->
        {:error, :refresh_failed}
      end)

      assert {:error, :refresh_failed} = Accounts.get_oauth_token(user.id, :google)
    end
  end

  describe "multiple providers" do
    test "same user can have tokens for different providers" do
      user = user_fixture()
      expires = DateTime.add(DateTime.utc_now(), 3600, :second)

      {:ok, _} =
        Accounts.store_oauth_token(user.id, :google, %{
          access_token: "google_access",
          refresh_token: "google_refresh",
          expires_at: expires,
          scopes: ["calendar"]
        })

      {:ok, _} =
        Accounts.store_oauth_token(user.id, :asana, %{
          access_token: "asana_access",
          refresh_token: "asana_refresh",
          expires_at: expires,
          scopes: ["default"]
        })

      assert {:ok, google} = Accounts.get_oauth_token(user.id, :google)
      assert {:ok, asana} = Accounts.get_oauth_token(user.id, :asana)
      assert google.access_token == "google_access"
      assert asana.access_token == "asana_access"
    end
  end
end
