defmodule Nora.Email.VIPTest do
  use Nora.DataCase

  alias Nora.Email.VIP

  import Nora.AccountsFixtures

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "add_sender/2" do
    test "adds a VIP sender", %{user: user} do
      attrs = %{email_address: "boss@work.com", name: "My Boss", tier_override: :"1"}
      assert {:ok, sender} = VIP.add_sender(user.id, attrs)
      assert sender.email_address == "boss@work.com"
      assert sender.name == "My Boss"
      assert sender.tier_override == :"1"
    end

    test "rejects duplicate email address for same user", %{user: user} do
      attrs = %{email_address: "boss@work.com"}
      assert {:ok, _} = VIP.add_sender(user.id, attrs)
      assert {:error, _changeset} = VIP.add_sender(user.id, attrs)
    end
  end

  describe "list_senders/1" do
    test "returns all VIP senders for a user", %{user: user} do
      {:ok, _} = VIP.add_sender(user.id, %{email_address: "a@example.com"})
      {:ok, _} = VIP.add_sender(user.id, %{email_address: "b@example.com"})

      senders = VIP.list_senders(user.id)
      assert length(senders) == 2
      assert Enum.map(senders, & &1.email_address) == ["a@example.com", "b@example.com"]
    end

    test "returns empty list for user with no VIP senders", %{user: user} do
      assert VIP.list_senders(user.id) == []
    end

    test "does not include other users' VIP senders", %{user: user} do
      other = user_fixture()
      {:ok, _} = VIP.add_sender(other.id, %{email_address: "other@example.com"})

      assert VIP.list_senders(user.id) == []
    end
  end

  describe "get_sender/2" do
    test "returns VIP sender by email address", %{user: user} do
      {:ok, _} = VIP.add_sender(user.id, %{email_address: "boss@work.com", name: "Boss"})
      sender = VIP.get_sender(user.id, "boss@work.com")
      assert sender.name == "Boss"
    end

    test "returns nil for non-existent sender", %{user: user} do
      assert VIP.get_sender(user.id, "nobody@example.com") == nil
    end
  end

  describe "remove_sender/2" do
    test "removes an existing VIP sender", %{user: user} do
      {:ok, _} = VIP.add_sender(user.id, %{email_address: "boss@work.com"})
      assert {:ok, _} = VIP.remove_sender(user.id, "boss@work.com")
      assert VIP.get_sender(user.id, "boss@work.com") == nil
    end

    test "returns error for non-existent sender", %{user: user} do
      assert {:error, :not_found} = VIP.remove_sender(user.id, "nobody@example.com")
    end
  end

  describe "vip?/2" do
    test "returns true for VIP sender", %{user: user} do
      {:ok, _} = VIP.add_sender(user.id, %{email_address: "boss@work.com"})
      assert VIP.vip?(user.id, "boss@work.com")
    end

    test "returns false for non-VIP sender", %{user: user} do
      refute VIP.vip?(user.id, "nobody@example.com")
    end
  end
end
