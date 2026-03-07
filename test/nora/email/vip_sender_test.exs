defmodule Nora.Email.VipSenderTest do
  use Nora.DataCase

  alias Nora.Email.VipSender

  import Nora.AccountsFixtures

  setup do
    user = user_fixture()
    {:ok, user: user}
  end

  describe "changeset/2" do
    test "valid with required fields", %{user: user} do
      attrs = %{user_id: user.id, email_address: "vip@example.com"}
      changeset = VipSender.changeset(%VipSender{}, attrs)
      assert changeset.valid?
    end

    test "valid with all fields", %{user: user} do
      attrs = %{
        user_id: user.id,
        email_address: "boss@work.com",
        name: "My Boss",
        tier_override: :"1"
      }

      changeset = VipSender.changeset(%VipSender{}, attrs)
      assert changeset.valid?
    end

    test "invalid without required fields" do
      changeset = VipSender.changeset(%VipSender{}, %{})
      refute changeset.valid?
      errors = errors_on(changeset)
      assert errors[:user_id]
      assert errors[:email_address]
    end

    test "invalid with malformed email address", %{user: user} do
      attrs = %{user_id: user.id, email_address: "not-an-email"}
      changeset = VipSender.changeset(%VipSender{}, attrs)
      refute changeset.valid?
      assert errors_on(changeset)[:email_address]
    end

    test "enforces unique email_address per user", %{user: user} do
      attrs = %{user_id: user.id, email_address: "dup@example.com"}
      {:ok, _} = Repo.insert(VipSender.changeset(%VipSender{}, attrs))

      {:error, changeset} = Repo.insert(VipSender.changeset(%VipSender{}, attrs))
      assert errors_on(changeset)[:user_id] || errors_on(changeset)[:email_address]
    end
  end
end
