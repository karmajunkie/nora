defmodule Nora.Email.TriageTest do
  @moduledoc false

  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Email
  alias Nora.Email.SenderCache
  alias Nora.Email.Triage
  alias Nora.Email.VIP

  setup :verify_on_exit!

  setup do
    # Clear cache between tests (SenderCache is started by the application)
    SenderCache.clear()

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

  describe "classify/2" do
    test "VIP sender with tier_override 1 is classified as tier 1", %{user: user} do
      {:ok, _vip} =
        VIP.add_sender(user.id, %{
          email_address: "boss@work.com",
          name: "Boss",
          tier_override: :"1"
        })

      stub(Nora.Channels.MockSMS, :send_message, fn _to, _body, _opts ->
        {:ok, %{sid: "test"}}
      end)

      message = create_email(user, %{from: "boss@work.com"})

      assert {:ok, updated} = Triage.classify(user, message)
      assert updated.tier == :"1"
    end

    test "VIP sender with tier_override 2 is classified as tier 2", %{user: user} do
      {:ok, _vip} =
        VIP.add_sender(user.id, %{
          email_address: "family@home.com",
          name: "Family",
          tier_override: :"2"
        })

      message = create_email(user, %{from: "family@home.com"})

      assert {:ok, updated} = Triage.classify(user, message)
      assert updated.tier == :"2"
    end

    test "VIP sender without tier_override defaults to tier 1", %{user: user} do
      {:ok, _vip} =
        VIP.add_sender(user.id, %{
          email_address: "ceo@corp.com",
          name: "CEO"
        })

      stub(Nora.Channels.MockSMS, :send_message, fn _to, _body, _opts ->
        {:ok, %{sid: "test"}}
      end)

      message = create_email(user, %{from: "ceo@corp.com"})

      assert {:ok, updated} = Triage.classify(user, message)
      assert updated.tier == :"1"
    end

    test "known newsletter sender in cache skips LLM and uses cached tier", %{user: user} do
      SenderCache.put(user.id, "newsletter@spam.com", :"3")

      message = create_email(user, %{from: "newsletter@spam.com"})

      # No LLM mock expectation — proves LLM is not called
      assert {:ok, updated} = Triage.classify(user, message)
      assert updated.tier == :"3"
    end

    test "cached sender with ignored tier is classified as ignored", %{user: user} do
      SenderCache.put(user.id, "promo@store.com", :ignored)

      message = create_email(user, %{from: "promo@store.com"})

      assert {:ok, updated} = Triage.classify(user, message)
      assert updated.tier == :ignored
    end

    test "Gmail Promotions label pre-filters to tier 3 without LLM", %{user: user} do
      message =
        create_email(user, %{
          from: "new-sender@marketing.com",
          label_ids: ["CATEGORY_PROMOTIONS"]
        })

      # No LLM mock — proves it's not called
      assert {:ok, updated} = Triage.classify(user, message)
      assert updated.tier == :"3"
    end

    test "Gmail Social label pre-filters to tier 3 without LLM", %{user: user} do
      message =
        create_email(user, %{
          from: "social@network.com",
          label_ids: ["CATEGORY_SOCIAL"]
        })

      assert {:ok, updated} = Triage.classify(user, message)
      assert updated.tier == :"3"
    end

    test "unknown sender is classified via triage LLM", %{user: user} do
      Nora.LLM.MockProvider
      |> expect(:chat, fn prompt, _opts ->
        assert prompt =~ "classify"
        {:ok, "2"}
      end)

      message =
        create_email(user, %{
          from: "unknown@company.com",
          subject: "Meeting tomorrow",
          snippet: "Can we meet tomorrow at 3pm?"
        })

      assert {:ok, updated} = Triage.classify(user, message)
      assert updated.tier == :"2"
    end

    test "LLM classification updates the sender cache", %{user: user} do
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok, "1"}
      end)

      stub(Nora.Channels.MockSMS, :send_message, fn _to, _body, _opts ->
        {:ok, %{sid: "test"}}
      end)

      message = create_email(user, %{from: "new-contact@example.com"})

      assert {:ok, _updated} = Triage.classify(user, message)
      assert {:ok, :"1"} = SenderCache.get(user.id, "new-contact@example.com")
    end

    test "VIP classification also updates sender cache", %{user: user} do
      {:ok, _vip} =
        VIP.add_sender(user.id, %{
          email_address: "vip@work.com",
          name: "VIP Person",
          tier_override: :"1"
        })

      stub(Nora.Channels.MockSMS, :send_message, fn _to, _body, _opts ->
        {:ok, %{sid: "test"}}
      end)

      message = create_email(user, %{from: "vip@work.com"})

      assert {:ok, _updated} = Triage.classify(user, message)
      assert {:ok, :"1"} = SenderCache.get(user.id, "vip@work.com")
    end

    test "Gmail category pre-filter also updates sender cache", %{user: user} do
      message =
        create_email(user, %{
          from: "promo@deals.com",
          label_ids: ["CATEGORY_PROMOTIONS"]
        })

      assert {:ok, _updated} = Triage.classify(user, message)
      assert {:ok, :"3"} = SenderCache.get(user.id, "promo@deals.com")
    end

    test "LLM failure returns error", %{user: user} do
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:error, :api_timeout}
      end)

      message = create_email(user, %{from: "timeout@example.com"})

      assert {:error, :api_timeout} = Triage.classify(user, message)
    end

    test "email content is only accessible by owning user (privacy)", %{user: user} do
      other_user = user_fixture()

      message = create_email(user, %{from: "private@sender.com"})

      # Trying to classify with wrong user should not find the VIP
      {:ok, _vip} =
        VIP.add_sender(other_user.id, %{
          email_address: "private@sender.com",
          name: "Other VIP",
          tier_override: :"1"
        })

      # The other user's VIP should not apply — goes to LLM instead
      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok, "3"}
      end)

      assert {:ok, updated} = Triage.classify(user, message)
      assert updated.tier == :"3"
    end
  end

  describe "Tier 1 SMS alert" do
    test "Tier 1 classification triggers SMS to user", %{user: user} do
      {:ok, _vip} =
        VIP.add_sender(user.id, %{
          email_address: "urgent@work.com",
          name: "Urgent Sender",
          tier_override: :"1"
        })

      Nora.Channels.MockSMS
      |> expect(:send_message, fn to, body, _opts ->
        assert to == user.phone_number
        assert body =~ "urgent@work.com"
        {:ok, %{sid: "test_sid"}}
      end)

      message =
        create_email(user, %{
          from: "urgent@work.com",
          subject: "Urgent: Server Down"
        })

      assert {:ok, updated} = Triage.classify(user, message)
      assert updated.tier == :"1"
    end

    test "Tier 2 classification does NOT trigger SMS", %{user: user} do
      {:ok, _vip} =
        VIP.add_sender(user.id, %{
          email_address: "briefing@work.com",
          name: "Briefing Sender",
          tier_override: :"2"
        })

      # No SMS mock expectation — proves SMS is not called

      message = create_email(user, %{from: "briefing@work.com"})

      assert {:ok, updated} = Triage.classify(user, message)
      assert updated.tier == :"2"
    end

    test "Tier 3 classification does NOT trigger SMS", %{user: user} do
      SenderCache.put(user.id, "newsletter@news.com", :"3")

      # No SMS mock expectation

      message = create_email(user, %{from: "newsletter@news.com"})

      assert {:ok, _updated} = Triage.classify(user, message)
    end
  end

  describe "processed_at" do
    test "classify sets processed_at on the message", %{user: user} do
      SenderCache.put(user.id, "known@sender.com", :"3")

      message = create_email(user, %{from: "known@sender.com"})
      assert is_nil(message.processed_at)

      assert {:ok, updated} = Triage.classify(user, message)
      refute is_nil(updated.processed_at)
    end
  end
end
