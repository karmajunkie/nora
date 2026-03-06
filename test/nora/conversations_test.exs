defmodule Nora.ConversationsTest do
  use Nora.DataCase

  alias Nora.Conversations
  alias Nora.Conversations.Conversation

  setup do
    user = Nora.AccountsFixtures.user_fixture()
    %{user: user}
  end

  describe "create_conversation/1" do
    test "creates a conversation with valid attributes", %{user: user} do
      attrs = %{
        user_id: user.id,
        channel: :api,
        direction: :inbound,
        content: "Hello Nora"
      }

      assert {:ok, %Conversation{} = conv} = Conversations.create_conversation(attrs)
      assert conv.user_id == user.id
      assert conv.channel == :api
      assert conv.direction == :inbound
      assert conv.content == "Hello Nora"
    end

    test "creates a conversation with intent", %{user: user} do
      attrs = %{
        user_id: user.id,
        channel: :api,
        direction: :inbound,
        content: "Schedule meeting",
        intent: %{"domain" => "calendar", "action" => "create"}
      }

      assert {:ok, %Conversation{} = conv} = Conversations.create_conversation(attrs)
      assert conv.intent == %{"domain" => "calendar", "action" => "create"}
    end

    test "fails without required fields" do
      assert {:error, changeset} = Conversations.create_conversation(%{})
      assert errors_on(changeset).user_id
      assert errors_on(changeset).channel
      assert errors_on(changeset).direction
      assert errors_on(changeset).content
    end
  end
end
