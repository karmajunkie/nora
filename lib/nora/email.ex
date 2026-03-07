defmodule Nora.Email do
  @moduledoc """
  Context module for the email domain.

  Provides data access operations for email messages — CRUD,
  querying, upserting from Gmail data, and tracking poll state.
  """

  import Ecto.Query

  alias Nora.Email.Message
  alias Nora.Repo

  @doc "Create an email message record."
  @spec create_message(map()) :: {:ok, Message.t()} | {:error, Ecto.Changeset.t()}
  def create_message(attrs) do
    %Message{}
    |> Message.changeset(attrs)
    |> Repo.insert()
  end

  @doc "Get an email message by ID."
  @spec get_message(integer()) :: Message.t() | nil
  def get_message(id) do
    Repo.get(Message, id)
  end

  @doc "Get an email message by user_id and gmail_id."
  @spec get_message_by_gmail_id(integer(), String.t()) :: Message.t() | nil
  def get_message_by_gmail_id(user_id, gmail_id) do
    Message
    |> where([m], m.user_id == ^user_id and m.gmail_id == ^gmail_id)
    |> Repo.one()
  end

  @doc "Update an email message."
  @spec update_message(Message.t(), map()) :: {:ok, Message.t()} | {:error, Ecto.Changeset.t()}
  def update_message(message, attrs) do
    message
    |> Message.changeset(attrs)
    |> Repo.update()
  end

  @doc "List emails for a user, optionally filtered by tier."
  @spec list_messages(integer(), keyword()) :: [Message.t()]
  def list_messages(user_id, opts \\ []) do
    query = from(m in Message, where: m.user_id == ^user_id, order_by: [desc: m.inserted_at])

    query =
      case Keyword.get(opts, :tier) do
        nil -> query
        tier -> where(query, [m], m.tier == ^tier)
      end

    Repo.all(query)
  end

  @doc """
  Upsert an email from Gmail API data.

  If the email already exists (by gmail_id), it is skipped.
  Otherwise, a new record is created with tier unset.
  """
  @spec upsert_from_gmail(integer(), map()) :: {:ok, Message.t()} | {:error, term()}
  def upsert_from_gmail(user_id, gmail_data) do
    gmail_id = gmail_data["id"]

    case get_message_by_gmail_id(user_id, gmail_id) do
      nil ->
        attrs = %{
          user_id: user_id,
          gmail_id: gmail_id,
          from: extract_header(gmail_data, "From"),
          to: extract_header(gmail_data, "To"),
          subject: extract_header(gmail_data, "Subject"),
          snippet: gmail_data["snippet"],
          label_ids: gmail_data["labelIds"] || []
        }

        create_message(attrs)

      existing ->
        {:ok, existing}
    end
  end

  @doc "Get the timestamp of the most recently fetched email for a user."
  @spec get_last_poll_at(integer()) :: DateTime.t() | nil
  def get_last_poll_at(user_id) do
    Message
    |> where([m], m.user_id == ^user_id)
    |> order_by([m], desc: m.inserted_at)
    |> limit(1)
    |> select([m], m.inserted_at)
    |> Repo.one()
  end

  # ── Private ────────────────────────────────────────────────

  defp extract_header(gmail_data, header_name) do
    gmail_data
    |> get_in(["payload", "headers"])
    |> List.wrap()
    |> Enum.find_value(fn
      %{"name" => ^header_name, "value" => value} -> value
      _ -> nil
    end)
  end
end
