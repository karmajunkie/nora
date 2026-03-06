defmodule Nora.Accounts do
  @moduledoc """
  The Accounts context.

  Manages user registration, authentication, and session lifecycle
  for household members.
  """

  import Ecto.Query, warn: false

  alias Nora.Repo

  alias Nora.Accounts.{OAuthToken, User, UserNotifier, UserToken}

  # ── Database getters ────────────────────────────────────────

  @doc """
  Gets a user by email.
  """
  @spec get_user_by_email(String.t()) :: User.t() | nil
  def get_user_by_email(email) when is_binary(email) do
    Repo.get_by(User, email: email)
  end

  @doc """
  Gets a user by phone number.
  """
  @spec get_user_by_phone(String.t()) :: User.t() | nil
  def get_user_by_phone(phone_number) when is_binary(phone_number) do
    Repo.get_by(User, phone_number: phone_number)
  end

  @doc """
  Gets a user by email and password.
  """
  @spec get_user_by_email_and_password(String.t(), String.t()) :: User.t() | nil
  def get_user_by_email_and_password(email, password)
      when is_binary(email) and is_binary(password) do
    user = Repo.get_by(User, email: email)
    if User.valid_password?(user, password), do: user
  end

  @doc """
  Gets a single user.

  Raises `Ecto.NoResultsError` if the User does not exist.
  """
  @spec get_user!(integer()) :: User.t()
  def get_user!(id), do: Repo.get!(User, id)

  @doc """
  Lists all household users.
  """
  @spec list_household_users() :: [User.t()]
  def list_household_users do
    Repo.all(User)
  end

  @doc """
  Gets a user by API token.
  """
  @spec get_user_by_api_token(String.t()) :: User.t() | nil
  def get_user_by_api_token(token) when is_binary(token) and byte_size(token) > 0 do
    Repo.get_by(User, api_token: token)
  end

  def get_user_by_api_token(_), do: nil

  @doc """
  Generates a unique API token for the given user.

  Returns `{:ok, token, updated_user}` on success.
  """
  @spec generate_api_token(User.t()) :: {:ok, String.t(), User.t()} | {:error, Ecto.Changeset.t()}
  def generate_api_token(%User{} = user) do
    token = Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)

    case user
         |> Ecto.Changeset.change(api_token: token)
         |> Repo.update() do
      {:ok, updated_user} -> {:ok, token, updated_user}
      {:error, changeset} -> {:error, changeset}
    end
  end

  # ── User registration ──────────────────────────────────────

  @doc """
  Registers a user with email, password, and phone number.
  """
  @spec register_user(map()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def register_user(attrs) do
    %User{}
    |> User.registration_changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking user registration changes.
  """
  @spec change_user_registration(User.t(), map(), keyword()) :: Ecto.Changeset.t()
  def change_user_registration(user, attrs \\ %{}, opts \\ []) do
    User.registration_changeset(user, attrs, opts)
  end

  # ── Settings ────────────────────────────────────────────────

  @doc """
  Checks whether the user is in sudo mode.

  The user is in sudo mode when the last authentication was done no further
  than 20 minutes ago. The limit can be given as second argument in minutes.
  """
  @spec sudo_mode?(User.t(), integer()) :: boolean()
  def sudo_mode?(user, minutes \\ -20)

  def sudo_mode?(%User{authenticated_at: ts}, minutes) when is_struct(ts, DateTime) do
    DateTime.after?(ts, DateTime.utc_now() |> DateTime.add(minutes, :minute))
  end

  def sudo_mode?(_user, _minutes), do: false

  @doc """
  Returns an `%Ecto.Changeset{}` for changing the user email.
  """
  @spec change_user_email(User.t(), map(), keyword()) :: Ecto.Changeset.t()
  def change_user_email(user, attrs \\ %{}, opts \\ []) do
    User.email_changeset(user, attrs, opts)
  end

  @doc """
  Updates the user email using the given token.

  If the token matches, the user email is updated and the token is deleted.
  """
  @spec update_user_email(User.t(), String.t()) :: {:ok, User.t()} | {:error, term()}
  def update_user_email(user, token) do
    context = "change:#{user.email}"

    Repo.transact(fn ->
      with {:ok, query} <- UserToken.verify_change_email_token_query(token, context),
           %UserToken{sent_to: email} <- Repo.one(query),
           {:ok, user} <- Repo.update(User.email_changeset(user, %{email: email})),
           {_count, _result} <-
             Repo.delete_all(from(UserToken, where: [user_id: ^user.id, context: ^context])) do
        {:ok, user}
      else
        _ -> {:error, :transaction_aborted}
      end
    end)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for changing the user password.
  """
  @spec change_user_password(User.t(), map(), keyword()) :: Ecto.Changeset.t()
  def change_user_password(user, attrs \\ %{}, opts \\ []) do
    User.password_changeset(user, attrs, opts)
  end

  @doc """
  Updates the user password.

  Returns a tuple with the updated user, as well as a list of expired tokens.
  """
  @spec update_user_password(User.t(), map()) ::
          {:ok, {User.t(), [UserToken.t()]}} | {:error, Ecto.Changeset.t()}
  def update_user_password(user, attrs) do
    user
    |> User.password_changeset(attrs)
    |> update_user_and_delete_all_tokens()
  end

  # ── Session ─────────────────────────────────────────────────

  @doc """
  Generates a session token.
  """
  @spec generate_user_session_token(User.t()) :: binary()
  def generate_user_session_token(user) do
    {token, user_token} = UserToken.build_session_token(user)
    Repo.insert!(user_token)
    token
  end

  @doc """
  Gets the user with the given signed token.

  If the token is valid `{user, token_inserted_at}` is returned, otherwise `nil` is returned.
  """
  @spec get_user_by_session_token(binary()) :: {User.t(), DateTime.t()} | nil
  def get_user_by_session_token(token) do
    {:ok, query} = UserToken.verify_session_token_query(token)
    Repo.one(query)
  end

  @doc """
  Gets the user with the given magic link token.
  """
  @spec get_user_by_magic_link_token(String.t()) :: User.t() | nil
  def get_user_by_magic_link_token(token) do
    with {:ok, query} <- UserToken.verify_magic_link_token_query(token),
         {user, _token} <- Repo.one(query) do
      user
    else
      _ -> nil
    end
  end

  @doc """
  Logs the user in by magic link.
  """
  @spec login_user_by_magic_link(String.t()) ::
          {:ok, {User.t(), [UserToken.t()]}} | {:error, :not_found}
  def login_user_by_magic_link(token) do
    {:ok, query} = UserToken.verify_magic_link_token_query(token)

    case Repo.one(query) do
      {%User{confirmed_at: nil, hashed_password: hash}, _token} when not is_nil(hash) ->
        raise """
        magic link log in is not allowed for unconfirmed users with a password set!

        This cannot happen with the default implementation, which indicates that you
        might have adapted the code to a different use case. Please make sure to read the
        "Mixing magic link and password registration" section of `mix help phx.gen.auth`.
        """

      {%User{confirmed_at: nil} = user, _token} ->
        user
        |> User.confirm_changeset()
        |> update_user_and_delete_all_tokens()

      {user, token} ->
        Repo.delete!(token)
        {:ok, {user, []}}

      nil ->
        {:error, :not_found}
    end
  end

  @doc """
  Delivers the update email instructions to the given user.
  """
  @spec deliver_user_update_email_instructions(User.t(), String.t(), (String.t() -> String.t())) ::
          {:ok, Swoosh.Email.t()}
  def deliver_user_update_email_instructions(%User{} = user, current_email, update_email_url_fun)
      when is_function(update_email_url_fun, 1) do
    {encoded_token, user_token} = UserToken.build_email_token(user, "change:#{current_email}")

    Repo.insert!(user_token)
    UserNotifier.deliver_update_email_instructions(user, update_email_url_fun.(encoded_token))
  end

  @doc """
  Delivers the magic link login instructions to the given user.
  """
  @spec deliver_login_instructions(User.t(), (String.t() -> String.t())) ::
          {:ok, Swoosh.Email.t()}
  def deliver_login_instructions(%User{} = user, magic_link_url_fun)
      when is_function(magic_link_url_fun, 1) do
    {encoded_token, user_token} = UserToken.build_email_token(user, "login")
    Repo.insert!(user_token)
    UserNotifier.deliver_login_instructions(user, magic_link_url_fun.(encoded_token))
  end

  @doc """
  Deletes the signed token with the given context.
  """
  @spec delete_user_session_token(binary()) :: :ok
  def delete_user_session_token(token) do
    Repo.delete_all(from(UserToken, where: [token: ^token, context: "session"]))
    :ok
  end

  # ── OAuth tokens ──────────────────────────────────────────────

  @doc """
  Gets the OAuth token for a user and provider.

  If the token is expired and a refresh token is available, it will
  automatically refresh the token via the configured OAuthHTTP module.

  Returns `{:ok, token}` or `{:error, reason}`.
  """
  @spec get_oauth_token(integer(), atom()) :: {:ok, OAuthToken.t()} | {:error, term()}
  def get_oauth_token(user_id, provider) do
    case Repo.get_by(OAuthToken, user_id: user_id, provider: provider) do
      nil ->
        {:error, :not_found}

      token ->
        if OAuthToken.expired?(token) do
          refresh_oauth_token(token)
        else
          {:ok, token}
        end
    end
  end

  @doc """
  Gets the OAuth token for a user and provider.

  Raises if the token is not found. Does not auto-refresh.
  """
  @spec get_oauth_token!(integer(), atom()) :: OAuthToken.t()
  def get_oauth_token!(user_id, provider) do
    Repo.get_by!(OAuthToken, user_id: user_id, provider: provider)
  end

  @doc """
  Stores (upserts) an OAuth token for a user and provider.

  If a token already exists for the user + provider combination,
  it is updated. Otherwise a new token is created.
  """
  @spec store_oauth_token(integer(), atom(), map()) ::
          {:ok, OAuthToken.t()} | {:error, Ecto.Changeset.t()}
  def store_oauth_token(user_id, provider, attrs) do
    attrs =
      attrs
      |> Map.put(:user_id, user_id)
      |> Map.put(:provider, provider)

    case Repo.get_by(OAuthToken, user_id: user_id, provider: provider) do
      nil ->
        %OAuthToken{}
        |> OAuthToken.changeset(attrs)
        |> Repo.insert()

      existing ->
        existing
        |> OAuthToken.changeset(attrs)
        |> Repo.update()
    end
  end

  # ── Private ─────────────────────────────────────────────────

  defp refresh_oauth_token(%OAuthToken{refresh_token: nil}) do
    {:error, :no_refresh_token}
  end

  defp refresh_oauth_token(%OAuthToken{} = token) do
    oauth_http = Application.get_env(:nora, :oauth_http, Nora.Accounts.OAuthHTTPClient)

    case oauth_http.refresh_token(token.provider, token.refresh_token) do
      {:ok, response} ->
        expires_at =
          DateTime.utc_now()
          |> DateTime.add(response[:expires_in] || 3600, :second)
          |> DateTime.truncate(:second)

        update_attrs = %{
          access_token: response.access_token,
          refresh_token: response[:refresh_token] || token.refresh_token,
          token_type: response[:token_type] || token.token_type,
          expires_at: expires_at
        }

        token
        |> OAuthToken.changeset(update_attrs)
        |> Repo.update()

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp update_user_and_delete_all_tokens(changeset) do
    Repo.transact(fn ->
      with {:ok, user} <- Repo.update(changeset) do
        tokens_to_expire = Repo.all_by(UserToken, user_id: user.id)

        Repo.delete_all(from(t in UserToken, where: t.id in ^Enum.map(tokens_to_expire, & &1.id)))

        {:ok, {user, tokens_to_expire}}
      end
    end)
  end
end
