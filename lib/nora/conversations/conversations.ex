defmodule Nora.Conversations do
  @moduledoc """
  Context module for managing conversation messages.

  Provides functions to create and query conversations between
  users and the assistant across all channels.
  """

  import Ecto.Query, warn: false

  alias Nora.Conversations.Conversation
  alias Nora.Repo

  @doc """
  Creates a conversation record.
  """
  @spec create_conversation(map()) :: {:ok, Conversation.t()} | {:error, Ecto.Changeset.t()}
  def create_conversation(attrs) do
    %Conversation{}
    |> Conversation.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Lists all conversations for a given user, ordered by insertion time.
  """
  @spec list_conversations_for_user(integer()) :: [Conversation.t()]
  def list_conversations_for_user(user_id) do
    Conversation
    |> where([c], c.user_id == ^user_id)
    |> order_by([c], asc: c.inserted_at)
    |> Repo.all()
  end
end
