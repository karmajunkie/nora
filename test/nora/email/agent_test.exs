defmodule Nora.Email.AgentTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Email
  alias Nora.Email.Agent, as: EmailAgent
  alias Nora.Email.SenderCache

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    SenderCache.clear()
    user = user_fixture()

    {:ok, _token} =
      Nora.Accounts.store_oauth_token(user.id, :google, %{
        access_token: "test-access-token",
        refresh_token: "test-refresh-token",
        expires_at: DateTime.add(DateTime.utc_now(), 3600, :second) |> DateTime.truncate(:second)
      })

    {:ok, user: user}
  end

  describe "list_emails/2" do
    test "returns emails for a user", %{user: user} do
      {:ok, _} = Email.create_message(%{user_id: user.id, gmail_id: "m1", from: "a@b.com"})
      assert {:ok, messages} = EmailAgent.list_emails(user.id)
      assert length(messages) == 1
    end

    test "returns empty list when no emails", %{user: user} do
      assert {:ok, []} = EmailAgent.list_emails(user.id)
    end
  end

  describe "fetch_emails/1" do
    test "fetches and stores new emails from Gmail", %{user: user} do
      Nora.Email.MockGmailAPI
      |> expect(:list_messages, fn _token, _opts ->
        {:ok, [%{"id" => "gmail_1"}, %{"id" => "gmail_2"}]}
      end)
      |> expect(:get_message, fn _token, "gmail_1" ->
        {:ok,
         %{
           "id" => "gmail_1",
           "snippet" => "Hello",
           "payload" => %{
             "headers" => [
               %{"name" => "From", "value" => "alice@example.com"},
               %{"name" => "Subject", "value" => "Hi"}
             ]
           }
         }}
      end)
      |> expect(:get_message, fn _token, "gmail_2" ->
        {:ok,
         %{
           "id" => "gmail_2",
           "snippet" => "Meeting",
           "payload" => %{
             "headers" => [
               %{"name" => "From", "value" => "bob@example.com"},
               %{"name" => "Subject", "value" => "Meeting tomorrow"}
             ]
           }
         }}
      end)

      # Triage runs on each new email — mock the LLM classification (2 triage + 2 action extraction)
      Nora.LLM.MockProvider
      |> expect(:chat, 4, fn _prompt, _opts -> {:ok, "2"} end)

      assert {:ok, 2} = EmailAgent.fetch_emails(user.id)

      messages = Email.list_messages(user.id)
      assert length(messages) == 2
      assert Enum.any?(messages, &(&1.from == "alice@example.com"))
      assert Enum.any?(messages, &(&1.from == "bob@example.com"))
    end

    test "skips already-fetched emails", %{user: user} do
      {:ok, _} =
        Email.create_message(%{user_id: user.id, gmail_id: "existing_1", from: "old@test.com"})

      Nora.Email.MockGmailAPI
      |> expect(:list_messages, fn _token, _opts ->
        {:ok, [%{"id" => "existing_1"}, %{"id" => "new_1"}]}
      end)
      |> expect(:get_message, fn _token, "new_1" ->
        {:ok,
         %{
           "id" => "new_1",
           "snippet" => "New email",
           "payload" => %{
             "headers" => [%{"name" => "From", "value" => "new@test.com"}]
           }
         }}
      end)

      # Triage runs on the new email
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts -> {:ok, "3"} end)

      assert {:ok, 1} = EmailAgent.fetch_emails(user.id)
    end

    test "returns error when no OAuth token" do
      no_token_user = user_fixture()

      assert {:error, :not_found} = EmailAgent.fetch_emails(no_token_user.id)
    end
  end

  describe "VIP sender management" do
    test "add and list VIP senders", %{user: user} do
      assert {:ok, sender} =
               EmailAgent.add_vip_sender(user.id, %{
                 email_address: "boss@work.com",
                 name: "Boss"
               })

      assert sender.email_address == "boss@work.com"

      assert {:ok, senders} = EmailAgent.list_vip_senders(user.id)
      assert length(senders) == 1
    end

    test "remove VIP sender", %{user: user} do
      {:ok, _} = EmailAgent.add_vip_sender(user.id, %{email_address: "boss@work.com"})
      assert :ok = EmailAgent.remove_vip_sender(user.id, "boss@work.com")
      assert {:ok, []} = EmailAgent.list_vip_senders(user.id)
    end

    test "removing non-existent sender returns error", %{user: user} do
      assert {:error, :not_found} = EmailAgent.remove_vip_sender(user.id, "nobody@test.com")
    end
  end

  describe "sender cache delegation" do
    test "cache miss for unknown sender" do
      assert EmailAgent.cached_classification(1, "unknown@test.com") == :miss
    end

    test "cache and retrieve classification" do
      EmailAgent.cache_classification(1, "known@test.com", :"1")
      assert {:ok, :"1"} = EmailAgent.cached_classification(1, "known@test.com")
    end
  end
end
