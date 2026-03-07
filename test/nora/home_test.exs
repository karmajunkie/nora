defmodule Nora.HomeTest do
  use Nora.DataCase

  alias Nora.Home
  alias Nora.Home.Message

  import Nora.AccountsFixtures

  describe "create_message/1" do
    test "creates a message with valid attrs" do
      user = user_fixture()

      assert {:ok, %Message{} = msg} =
               Home.create_message(%{
                 user_id: user.id,
                 content: "Don't forget to pick up Jake!",
                 posted_at: DateTime.utc_now()
               })

      assert msg.content == "Don't forget to pick up Jake!"
      assert msg.user_id == user.id
    end

    test "creates a message without a user (system message)" do
      assert {:ok, %Message{} = msg} =
               Home.create_message(%{
                 content: "Welcome home!",
                 posted_at: DateTime.utc_now()
               })

      assert msg.content == "Welcome home!"
      assert is_nil(msg.user_id)
    end

    test "fails without content" do
      assert {:error, changeset} =
               Home.create_message(%{posted_at: DateTime.utc_now()})

      assert %{content: ["can't be blank"]} = errors_on(changeset)
    end

    test "fails with content exceeding 500 characters" do
      long_content = String.duplicate("a", 501)

      assert {:error, changeset} =
               Home.create_message(%{
                 content: long_content,
                 posted_at: DateTime.utc_now()
               })

      assert %{content: [_]} = errors_on(changeset)
    end

    test "broadcasts message_posted on PubSub" do
      Phoenix.PubSub.subscribe(Nora.PubSub, "home_display")
      user = user_fixture()

      {:ok, _msg} =
        Home.create_message(%{
          user_id: user.id,
          content: "Test broadcast",
          posted_at: DateTime.utc_now()
        })

      assert_receive {:message_posted, %Nora.Home.Message{content: "Test broadcast"}}
    end
  end

  describe "list_active_messages/0" do
    test "returns non-expired messages in descending order" do
      now = DateTime.utc_now()
      user = user_fixture()

      {:ok, _old} =
        Home.create_message(%{
          user_id: user.id,
          content: "Old message",
          posted_at: DateTime.add(now, -3600)
        })

      {:ok, _new} =
        Home.create_message(%{
          user_id: user.id,
          content: "New message",
          posted_at: now
        })

      messages = Home.list_active_messages()
      assert length(messages) == 2
      assert hd(messages).content == "New message"
    end

    test "excludes expired messages" do
      now = DateTime.utc_now()
      user = user_fixture()

      {:ok, _expired} =
        Home.create_message(%{
          user_id: user.id,
          content: "Expired",
          posted_at: DateTime.add(now, -7200),
          expires_at: DateTime.add(now, -3600)
        })

      {:ok, _active} =
        Home.create_message(%{
          user_id: user.id,
          content: "Active",
          posted_at: now
        })

      messages = Home.list_active_messages()
      assert length(messages) == 1
      assert hd(messages).content == "Active"
    end

    test "preloads user association" do
      user = user_fixture()

      {:ok, _} =
        Home.create_message(%{
          user_id: user.id,
          content: "With user",
          posted_at: DateTime.utc_now()
        })

      [msg] = Home.list_active_messages()
      assert msg.user.email == user.email
    end
  end

  describe "get_message/1" do
    test "returns message with preloaded user" do
      user = user_fixture()

      {:ok, created} =
        Home.create_message(%{
          user_id: user.id,
          content: "Get me",
          posted_at: DateTime.utc_now()
        })

      msg = Home.get_message(created.id)
      assert msg.content == "Get me"
      assert msg.user.email == user.email
    end

    test "returns nil for non-existent message" do
      assert is_nil(Home.get_message(999_999))
    end
  end

  describe "delete_message/1" do
    test "deletes a message" do
      user = user_fixture()

      {:ok, msg} =
        Home.create_message(%{
          user_id: user.id,
          content: "Delete me",
          posted_at: DateTime.utc_now()
        })

      assert {:ok, _} = Home.delete_message(msg)
      assert is_nil(Home.get_message(msg.id))
    end
  end
end
