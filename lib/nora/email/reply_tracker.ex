defmodule Nora.Email.ReplyTracker do
  @moduledoc """
  Tracks email threads awaiting a reply.

  When an outbound email is detected (user sent a message), the thread
  is marked as awaiting a reply. When an inbound reply arrives in the
  same thread, the tracking flag is cleared.
  """

  alias Nora.Email
  alias Nora.Email.Message

  import Ecto.Query

  require Logger

  @doc """
  Track reply status for a message.

  - Outbound messages: marks the message as `needs_reply: true`
  - Inbound messages: clears `needs_reply` on all outbound messages in the same thread

  Messages without a `thread_id` are not tracked.

  Returns `{:ok, message}`.
  """
  @spec track(Message.t()) :: {:ok, Message.t()} | {:error, term()}
  def track(%Message{thread_id: nil} = message) do
    Email.update_message(message, %{needs_reply: false})
  end

  def track(%Message{direction: :outbound} = message) do
    Email.update_message(message, %{
      needs_reply: true,
      last_reply_at: DateTime.utc_now(:second)
    })
  end

  def track(%Message{direction: :inbound, thread_id: thread_id, user_id: user_id} = message) do
    # Clear needs_reply on all outbound messages in this thread
    clear_thread_replies(user_id, thread_id)
    Email.update_message(message, %{needs_reply: false})
  end

  # ── Private ────────────────────────────────────────────────

  defp clear_thread_replies(user_id, thread_id) do
    from(m in Message,
      where:
        m.user_id == ^user_id and
          m.thread_id == ^thread_id and
          m.needs_reply == true
    )
    |> Nora.Repo.update_all(set: [needs_reply: false])
  end
end
