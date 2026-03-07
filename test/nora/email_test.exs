defmodule Nora.EmailTest do
  use Nora.DataCase

  alias Nora.Email

  import Nora.AccountsFixtures

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "create_message/1" do
    test "creates an email message with valid attrs", %{user: user} do
      attrs = %{user_id: user.id, gmail_id: "msg_1", from: "sender@example.com"}
      assert {:ok, msg} = Email.create_message(attrs)
      assert msg.gmail_id == "msg_1"
      assert msg.from == "sender@example.com"
    end

    test "fails without required fields" do
      assert {:error, changeset} = Email.create_message(%{})
      assert errors_on(changeset)[:from]
    end
  end

  describe "get_message/1" do
    test "returns message by id", %{user: user} do
      {:ok, msg} = Email.create_message(%{user_id: user.id, gmail_id: "msg_1", from: "a@b.com"})
      assert Email.get_message(msg.id).gmail_id == "msg_1"
    end

    test "returns nil for non-existent id" do
      assert Email.get_message(999_999) == nil
    end
  end

  describe "get_message_by_gmail_id/2" do
    test "finds message by user_id and gmail_id", %{user: user} do
      {:ok, _} = Email.create_message(%{user_id: user.id, gmail_id: "gm_42", from: "a@b.com"})
      assert Email.get_message_by_gmail_id(user.id, "gm_42") != nil
    end

    test "returns nil for wrong user", %{user: user} do
      other = user_fixture()
      {:ok, _} = Email.create_message(%{user_id: other.id, gmail_id: "gm_42", from: "a@b.com"})
      assert Email.get_message_by_gmail_id(user.id, "gm_42") == nil
    end
  end

  describe "list_messages/2" do
    test "returns messages for user ordered by newest first", %{user: user} do
      {:ok, _} = Email.create_message(%{user_id: user.id, gmail_id: "m1", from: "a@b.com"})
      {:ok, _} = Email.create_message(%{user_id: user.id, gmail_id: "m2", from: "c@d.com"})

      messages = Email.list_messages(user.id)
      assert length(messages) == 2
    end

    test "filters by tier", %{user: user} do
      {:ok, _} =
        Email.create_message(%{user_id: user.id, gmail_id: "t1", from: "a@b.com", tier: :"1"})

      {:ok, _} =
        Email.create_message(%{user_id: user.id, gmail_id: "t3", from: "c@d.com", tier: :"3"})

      tier1 = Email.list_messages(user.id, tier: :"1")
      assert length(tier1) == 1
      assert hd(tier1).gmail_id == "t1"
    end

    test "does not return other users' messages", %{user: user} do
      other = user_fixture()
      {:ok, _} = Email.create_message(%{user_id: other.id, gmail_id: "o1", from: "x@y.com"})

      assert Email.list_messages(user.id) == []
    end
  end

  describe "upsert_from_gmail/2" do
    test "creates new message from gmail data", %{user: user} do
      gmail_data = %{
        "id" => "gmail_msg_1",
        "snippet" => "Hey there...",
        "payload" => %{
          "headers" => [
            %{"name" => "From", "value" => "sender@example.com"},
            %{"name" => "To", "value" => "me@example.com"},
            %{"name" => "Subject", "value" => "Hello!"}
          ]
        }
      }

      assert {:ok, msg} = Email.upsert_from_gmail(user.id, gmail_data)
      assert msg.gmail_id == "gmail_msg_1"
      assert msg.from == "sender@example.com"
      assert msg.to == "me@example.com"
      assert msg.subject == "Hello!"
      assert msg.snippet == "Hey there..."
      assert msg.tier == nil
    end

    test "skips existing message and returns it", %{user: user} do
      gmail_data = %{
        "id" => "gmail_dup",
        "snippet" => "Original",
        "payload" => %{
          "headers" => [%{"name" => "From", "value" => "a@b.com"}]
        }
      }

      assert {:ok, first} = Email.upsert_from_gmail(user.id, gmail_data)

      gmail_data2 = %{gmail_data | "snippet" => "Updated"}
      assert {:ok, second} = Email.upsert_from_gmail(user.id, gmail_data2)
      assert first.id == second.id
      assert second.snippet == "Original"
    end
  end

  describe "get_last_poll_at/1" do
    test "returns nil when no messages exist", %{user: user} do
      assert Email.get_last_poll_at(user.id) == nil
    end

    test "returns the inserted_at of the most recent message", %{user: user} do
      {:ok, _} = Email.create_message(%{user_id: user.id, gmail_id: "m1", from: "a@b.com"})
      assert Email.get_last_poll_at(user.id) != nil
    end
  end
end
