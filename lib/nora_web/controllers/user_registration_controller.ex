defmodule NoraWeb.UserRegistrationController do
  @moduledoc """
  Handles user registration for household members.
  """

  use NoraWeb, :controller

  alias Nora.Accounts
  alias Nora.Accounts.User

  @doc false
  def new(conn, _params) do
    changeset = Accounts.change_user_registration(%User{})
    render(conn, :new, changeset: changeset)
  end

  @doc false
  def create(conn, %{"user" => user_params}) do
    case Accounts.register_user(user_params) do
      {:ok, user} ->
        conn
        |> put_flash(:info, "Account created successfully.")
        |> NoraWeb.UserAuth.log_in_user(user, user_params)

      {:error, %Ecto.Changeset{} = changeset} ->
        render(conn, :new, changeset: changeset)
    end
  end
end
