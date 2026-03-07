defmodule Nora.Email.NudgeWorkerTest do
  @moduledoc false

  use Nora.DataCase
  use Oban.Testing, repo: Nora.Repo

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Email
  alias Nora.Email.NudgeWorker

  setup :verify_on_exit!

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

  describe "perform/1" do
    test "sends SMS nudge for threads awaiting reply > 3 days", %{user: user} do
      three_days_ago = DateTime.add(DateTime.utc_now(:second), -4, :day)

      _stale =
        create_email(user, %{
          direction: :outbound,
          thread_id: "stale_thread",
          needs_reply: true,
          last_reply_at: three_days_ago,
          from: "me@example.com",
          to: "client@example.com",
          subject: "Project Update"
        })

      Nora.Channels.MockSMS
      |> expect(:send_message, fn to, body, _opts ->
        assert to == user.phone_number
        assert body =~ "Still no reply"
        assert body =~ "Project Update"
        {:ok, %{sid: "nudge_sid"}}
      end)

      assert :ok = perform_job(NudgeWorker, %{"user_id" => user.id})
    end

    test "does not nudge threads less than 3 days old", %{user: user} do
      one_day_ago = DateTime.add(DateTime.utc_now(:second), -1, :day)

      _recent =
        create_email(user, %{
          direction: :outbound,
          thread_id: "recent_thread",
          needs_reply: true,
          last_reply_at: one_day_ago,
          subject: "Recent email"
        })

      # No SMS mock — proves no SMS is sent

      assert :ok = perform_job(NudgeWorker, %{"user_id" => user.id})
    end

    test "does not nudge already-nudged threads", %{user: user} do
      four_days_ago = DateTime.add(DateTime.utc_now(:second), -4, :day)

      _nudged =
        create_email(user, %{
          direction: :outbound,
          thread_id: "nudged_thread",
          needs_reply: true,
          last_reply_at: four_days_ago,
          nudge_sent_at: DateTime.utc_now(:second),
          subject: "Already nudged"
        })

      # No SMS mock — proves no SMS is sent

      assert :ok = perform_job(NudgeWorker, %{"user_id" => user.id})
    end

    test "marks message as nudged after sending", %{user: user} do
      four_days_ago = DateTime.add(DateTime.utc_now(:second), -4, :day)

      stale =
        create_email(user, %{
          direction: :outbound,
          thread_id: "nudge_mark_thread",
          needs_reply: true,
          last_reply_at: four_days_ago,
          subject: "Needs nudge"
        })

      stub(Nora.Channels.MockSMS, :send_message, fn _to, _body, _opts ->
        {:ok, %{sid: "test"}}
      end)

      assert :ok = perform_job(NudgeWorker, %{"user_id" => user.id})

      updated = Email.get_message(stale.id)
      refute is_nil(updated.nudge_sent_at)
    end
  end
end
