defmodule Nora.Conversations.ConversationTest do
  use Nora.DataCase

  alias Nora.Conversations.Conversation

  import Nora.AccountsFixtures

  describe "changeset/2" do
    setup do
      user = user_fixture()
      %{user: user}
    end

    test "valid changeset with all required fields", %{user: user} do
      attrs = %{
        user_id: user.id,
        channel: :sms,
        direction: :inbound,
        content: "Hello, what's on my schedule today?"
      }

      changeset = Conversation.changeset(%Conversation{}, attrs)
      assert changeset.valid?
    end

    test "valid changeset with optional intent field", %{user: user} do
      attrs = %{
        user_id: user.id,
        channel: :web,
        direction: :outbound,
        content: "Here's your schedule for today.",
        intent: %{"domain" => "calendar", "action" => "query"}
      }

      changeset = Conversation.changeset(%Conversation{}, attrs)
      assert changeset.valid?
    end

    test "requires user_id", %{user: _user} do
      attrs = %{channel: :sms, direction: :inbound, content: "Hello"}
      changeset = Conversation.changeset(%Conversation{}, attrs)
      assert %{user_id: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires channel", %{user: user} do
      attrs = %{user_id: user.id, direction: :inbound, content: "Hello"}
      changeset = Conversation.changeset(%Conversation{}, attrs)
      assert %{channel: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires direction", %{user: user} do
      attrs = %{user_id: user.id, channel: :sms, content: "Hello"}
      changeset = Conversation.changeset(%Conversation{}, attrs)
      assert %{direction: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires content", %{user: user} do
      attrs = %{user_id: user.id, channel: :sms, direction: :inbound}
      changeset = Conversation.changeset(%Conversation{}, attrs)
      assert %{content: ["can't be blank"]} = errors_on(changeset)
    end

    test "rejects invalid channel value", %{user: user} do
      attrs = %{
        user_id: user.id,
        channel: :carrier_pigeon,
        direction: :inbound,
        content: "Hello"
      }

      changeset = Conversation.changeset(%Conversation{}, attrs)
      assert %{channel: ["is invalid"]} = errors_on(changeset)
    end

    test "rejects invalid direction value", %{user: user} do
      attrs = %{
        user_id: user.id,
        channel: :sms,
        direction: :sideways,
        content: "Hello"
      }

      changeset = Conversation.changeset(%Conversation{}, attrs)
      assert %{direction: ["is invalid"]} = errors_on(changeset)
    end

    test "accepts all valid channel values", %{user: user} do
      for channel <- [:sms, :voice, :web] do
        attrs = %{
          user_id: user.id,
          channel: channel,
          direction: :inbound,
          content: "Hello"
        }

        changeset = Conversation.changeset(%Conversation{}, attrs)
        assert changeset.valid?, "expected channel #{channel} to be valid"
      end
    end

    test "accepts all valid direction values", %{user: user} do
      for direction <- [:inbound, :outbound] do
        attrs = %{
          user_id: user.id,
          channel: :sms,
          direction: direction,
          content: "Hello"
        }

        changeset = Conversation.changeset(%Conversation{}, attrs)
        assert changeset.valid?, "expected direction #{direction} to be valid"
      end
    end
  end

  describe "persistence" do
    setup do
      user = user_fixture()
      %{user: user}
    end

    test "inserts a conversation with valid data", %{user: user} do
      attrs = %{
        user_id: user.id,
        channel: :sms,
        direction: :inbound,
        content: "What's for dinner tonight?"
      }

      assert {:ok, conversation} =
               %Conversation{}
               |> Conversation.changeset(attrs)
               |> Repo.insert()

      assert conversation.user_id == user.id
      assert conversation.channel == :sms
      assert conversation.direction == :inbound
      assert conversation.content == "What's for dinner tonight?"
      assert conversation.inserted_at
    end

    test "enforces foreign key constraint on user_id" do
      attrs = %{
        user_id: -1,
        channel: :sms,
        direction: :inbound,
        content: "Hello"
      }

      assert_raise Ecto.ConstraintError, fn ->
        %Conversation{}
        |> Conversation.changeset(attrs)
        |> Repo.insert!()
      end
    end

    test "preloads user association", %{user: user} do
      {:ok, conversation} =
        %Conversation{}
        |> Conversation.changeset(%{
          user_id: user.id,
          channel: :web,
          direction: :outbound,
          content: "Good morning!"
        })
        |> Repo.insert()

      conversation = Repo.preload(conversation, :user)
      assert conversation.user.id == user.id
      assert conversation.user.email == user.email
    end
  end
end
