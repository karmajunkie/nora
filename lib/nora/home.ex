defmodule Nora.Home do
  @moduledoc """
  Context module for the family home display message board.

  Manages CRUD operations for messages displayed on the shared
  home display. Messages can optionally expire and are visible
  to all household members.
  """

  import Ecto.Query

  alias Nora.Home.Message
  alias Nora.Repo

  # ── Public API ──────────────────────────────────────────────

  @doc """
  Create a new home message and broadcast it.
  """
  @spec create_message(map()) :: {:ok, Message.t()} | {:error, Ecto.Changeset.t()}
  def create_message(attrs) do
    %Message{}
    |> Message.changeset(attrs)
    |> Repo.insert()
    |> tap(fn
      {:ok, message} ->
        message = Repo.preload(message, :user)
        Phoenix.PubSub.broadcast(Nora.PubSub, "home_display", {:message_posted, message})

      _ ->
        :ok
    end)
  end

  @doc """
  List active (non-expired) messages, most recent first.
  """
  @spec list_active_messages() :: [Message.t()]
  def list_active_messages do
    now = DateTime.utc_now()

    Message
    |> where([m], is_nil(m.expires_at) or m.expires_at > ^now)
    |> order_by([m], desc: m.posted_at)
    |> limit(20)
    |> preload(:user)
    |> Repo.all()
  end

  @doc """
  Delete a home message.
  """
  @spec delete_message(Message.t()) :: {:ok, Message.t()} | {:error, Ecto.Changeset.t()}
  def delete_message(%Message{} = message) do
    Repo.delete(message)
  end

  @doc """
  Get a message by ID.
  """
  @spec get_message(integer()) :: Message.t() | nil
  def get_message(id) do
    Message
    |> preload(:user)
    |> Repo.get(id)
  end

  @doc """
  Return a changeset for a new message (for forms).
  """
  @spec change_message(Message.t(), map()) :: Ecto.Changeset.t()
  def change_message(%Message{} = message, attrs \\ %{}) do
    Message.changeset(message, attrs)
  end
end
