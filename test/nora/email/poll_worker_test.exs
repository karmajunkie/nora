defmodule Nora.Email.PollWorkerTest do
  use Nora.DataCase
  use Oban.Testing, repo: Nora.Repo

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Email
  alias Nora.Email.PollWorker

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    user = user_fixture()

    {:ok, _token} =
      Nora.Accounts.store_oauth_token(user.id, :google, %{
        access_token: "test-access-token",
        refresh_token: "test-refresh-token",
        expires_at: DateTime.add(DateTime.utc_now(), 3600, :second) |> DateTime.truncate(:second)
      })

    {:ok, user: user}
  end

  describe "perform/1" do
    test "polls new emails and stores them", %{user: user} do
      Nora.Email.MockGmailAPI
      |> expect(:list_messages, fn _token, _opts ->
        {:ok, [%{"id" => "poll_msg_1"}]}
      end)
      |> expect(:get_message, fn _token, "poll_msg_1" ->
        {:ok,
         %{
           "id" => "poll_msg_1",
           "snippet" => "Polled",
           "payload" => %{
             "headers" => [%{"name" => "From", "value" => "poller@test.com"}]
           }
         }}
      end)

      # Triage runs on each new email
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts -> {:ok, "3"} end)

      assert :ok = perform_job(PollWorker, %{user_id: user.id})

      messages = Email.list_messages(user.id)
      assert length(messages) == 1
      assert hd(messages).gmail_id == "poll_msg_1"
    end

    test "processes only new emails since last poll", %{user: user} do
      # Pre-existing email
      {:ok, _} =
        Email.create_message(%{user_id: user.id, gmail_id: "old_msg", from: "old@test.com"})

      Nora.Email.MockGmailAPI
      |> expect(:list_messages, fn _token, _opts ->
        {:ok, [%{"id" => "old_msg"}, %{"id" => "new_msg"}]}
      end)
      |> expect(:get_message, fn _token, "new_msg" ->
        {:ok,
         %{
           "id" => "new_msg",
           "snippet" => "New",
           "payload" => %{
             "headers" => [%{"name" => "From", "value" => "new@test.com"}]
           }
         }}
      end)

      # Triage runs on the new email
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts -> {:ok, "3"} end)

      assert :ok = perform_job(PollWorker, %{user_id: user.id})

      messages = Email.list_messages(user.id)
      assert length(messages) == 2
    end
  end
end
