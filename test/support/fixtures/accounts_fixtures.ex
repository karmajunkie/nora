defmodule Nora.AccountsFixtures do
  @moduledoc """
  This module defines test helpers for creating
  entities via the `Nora.Accounts` context.
  """

  import Ecto.Query

  alias Nora.Accounts
  alias Nora.Accounts.Scope

  @doc "Generate a unique user email."
  def unique_user_email, do: "user#{System.unique_integer()}@example.com"

  @doc "Generate a unique phone number in E.164 format."
  def unique_user_phone do
    num = :rand.uniform(9_999_999) |> Integer.to_string() |> String.pad_leading(7, "0")
    "+1555#{num}"
  end

  @doc "Return a valid user password."
  def valid_user_password, do: "hello world!"

  @doc "Return valid user attributes with defaults merged."
  def valid_user_attributes(attrs \\ %{}) do
    Enum.into(attrs, %{
      email: unique_user_email(),
      password: valid_user_password(),
      phone_number: unique_user_phone()
    })
  end

  @doc "Create an unconfirmed user."
  def unconfirmed_user_fixture(attrs \\ %{}) do
    {:ok, user} =
      attrs
      |> valid_user_attributes()
      |> Accounts.register_user()

    user
  end

  @doc "Create a confirmed user fixture."
  def user_fixture(attrs \\ %{}) do
    user = unconfirmed_user_fixture(attrs)

    # Directly confirm without magic link since we now register with password
    user
    |> Accounts.User.confirm_changeset()
    |> Nora.Repo.update!()
  end

  @doc "Create a scope fixture for a user."
  def user_scope_fixture do
    user = user_fixture()
    user_scope_fixture(user)
  end

  @doc "Create a scope fixture from an existing user."
  def user_scope_fixture(user) do
    Scope.for_user(user)
  end

  @doc "Extract a user token from a function that generates one."
  def extract_user_token(fun) do
    {:ok, captured_email} = fun.(&"[TOKEN]#{&1}[TOKEN]")
    [_, token | _] = String.split(captured_email.text_body, "[TOKEN]")
    token
  end

  @doc "Override the authenticated_at field for a token."
  def override_token_authenticated_at(token, authenticated_at) when is_binary(token) do
    Nora.Repo.update_all(
      from(t in Accounts.UserToken,
        where: t.token == ^token
      ),
      set: [authenticated_at: authenticated_at]
    )
  end

  @doc "Generate a magic link token for a user."
  def generate_user_magic_link_token(user) do
    {encoded_token, user_token} = Accounts.UserToken.build_email_token(user, "login")
    Nora.Repo.insert!(user_token)
    {encoded_token, user_token.token}
  end

  @doc "Offset a token's timestamps."
  def offset_user_token(token, amount_to_add, unit) do
    dt = DateTime.add(DateTime.utc_now(:second), amount_to_add, unit)

    Nora.Repo.update_all(
      from(ut in Accounts.UserToken, where: ut.token == ^token),
      set: [inserted_at: dt, authenticated_at: dt]
    )
  end
end
