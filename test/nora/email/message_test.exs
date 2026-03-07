defmodule Nora.Email.MessageTest do
  use Nora.DataCase

  alias Nora.Email.Message

  import Nora.AccountsFixtures

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "changeset/2" do
    test "valid with required fields", %{user: user} do
      attrs = %{user_id: user.id, gmail_id: "msg_123", from: "sender@example.com"}
      changeset = Message.changeset(%Message{}, attrs)
      assert changeset.valid?
    end

    test "valid with all fields", %{user: user} do
      attrs = %{
        user_id: user.id,
        gmail_id: "msg_123",
        from: "sender@example.com",
        to: "me@example.com",
        subject: "Hello",
        snippet: "Preview text...",
        tier: :"1",
        action_items: %{"items" => ["review doc"]},
        needs_reply: true,
        last_reply_at: ~U[2026-03-06 10:00:00Z],
        processed_at: ~U[2026-03-06 10:00:00Z]
      }

      changeset = Message.changeset(%Message{}, attrs)
      assert changeset.valid?
    end

    test "invalid without required fields" do
      changeset = Message.changeset(%Message{}, %{})
      refute changeset.valid?
      errors = errors_on(changeset)
      assert errors[:user_id]
      assert errors[:gmail_id]
      assert errors[:from]
    end

    test "enforces unique gmail_id per user", %{user: user} do
      attrs = %{user_id: user.id, gmail_id: "msg_dup", from: "sender@example.com"}
      {:ok, _} = Repo.insert(Message.changeset(%Message{}, attrs))

      {:error, changeset} = Repo.insert(Message.changeset(%Message{}, attrs))
      assert errors_on(changeset)[:user_id] || errors_on(changeset)[:gmail_id]
    end
  end
end
