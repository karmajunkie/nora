defmodule Nora.Email.ReplyTrackerTest do
  @moduledoc false

  use Nora.DataCase

  import Nora.AccountsFixtures

  alias Nora.Email
  alias Nora.Email.ReplyTracker

  setup do
    user = user_fixture()
    %{user: user}
  end

  defp create_email(user, attrs) do
    defaults = %{
      user_id: user.id,
      gmail_id: "gmail_#{System.unique_integer([:positive])}",
      from: "sender@example.com",
      subject: "Test Subject",
      snippet: "Test snippet content"
    }

    {:ok, message} = Email.create_message(Map.merge(defaults, attrs))
    message
  end

  describe "track/1" do
    test "marks outbound email as needs_reply", %{user: user} do
      message =
        create_email(user, %{
          direction: :outbound,
          thread_id: "thread_1"
        })

      assert {:ok, updated} = ReplyTracker.track(message)
      assert updated.needs_reply == true
      assert updated.last_reply_at != nil
    end

    test "does not mark inbound email as needs_reply", %{user: user} do
      message =
        create_email(user, %{
          direction: :inbound,
          thread_id: "thread_2"
        })

      assert {:ok, updated} = ReplyTracker.track(message)
      assert updated.needs_reply == false
    end

    test "clears needs_reply on thread when inbound reply arrives", %{user: user} do
      # Create outbound message first
      outbound =
        create_email(user, %{
          direction: :outbound,
          thread_id: "thread_3",
          needs_reply: true,
          last_reply_at: DateTime.utc_now(:second)
        })

      assert outbound.needs_reply == true

      # Now an inbound reply arrives in the same thread
      inbound =
        create_email(user, %{
          direction: :inbound,
          thread_id: "thread_3",
          from: "other@example.com"
        })

      assert {:ok, _updated} = ReplyTracker.track(inbound)

      # The outbound message should no longer be marked as needs_reply
      refreshed = Email.get_message(outbound.id)
      assert refreshed.needs_reply == false
    end

    test "does not track messages without a thread_id", %{user: user} do
      message = create_email(user, %{direction: :outbound, thread_id: nil})

      assert {:ok, updated} = ReplyTracker.track(message)
      assert updated.needs_reply == false
    end
  end

  describe "threads_awaiting_reply/2" do
    test "returns threads where last outbound message has no inbound reply", %{user: user} do
      _outbound =
        create_email(user, %{
          direction: :outbound,
          thread_id: "thread_stale",
          needs_reply: true,
          last_reply_at: ~U[2026-03-01 00:00:00Z]
        })

      results = Email.threads_awaiting_reply(user.id)
      assert length(results) == 1
      assert hd(results).thread_id == "thread_stale"
    end

    test "filters by older_than", %{user: user} do
      _recent =
        create_email(user, %{
          direction: :outbound,
          thread_id: "thread_recent",
          needs_reply: true,
          last_reply_at: ~U[2026-03-06 00:00:00Z]
        })

      _old =
        create_email(user, %{
          direction: :outbound,
          thread_id: "thread_old",
          needs_reply: true,
          last_reply_at: ~U[2026-03-01 00:00:00Z]
        })

      threshold = ~U[2026-03-04 00:00:00Z]
      results = Email.threads_awaiting_reply(user.id, older_than: threshold)
      assert length(results) == 1
      assert hd(results).thread_id == "thread_old"
    end

    test "excludes already-nudged threads when not_nudged: true", %{user: user} do
      _nudged =
        create_email(user, %{
          direction: :outbound,
          thread_id: "thread_nudged",
          needs_reply: true,
          last_reply_at: ~U[2026-03-01 00:00:00Z],
          nudge_sent_at: ~U[2026-03-04 00:00:00Z]
        })

      _not_nudged =
        create_email(user, %{
          direction: :outbound,
          thread_id: "thread_not_nudged",
          needs_reply: true,
          last_reply_at: ~U[2026-03-01 00:00:00Z]
        })

      results = Email.threads_awaiting_reply(user.id, not_nudged: true)
      assert length(results) == 1
      assert hd(results).thread_id == "thread_not_nudged"
    end
  end
end
