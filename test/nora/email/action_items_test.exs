defmodule Nora.Email.ActionItemsTest do
  @moduledoc false

  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Email
  alias Nora.Email.ActionItems

  setup :verify_on_exit!

  setup do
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

  describe "extract/2" do
    test "extracts action items from a Tier 1 email via LLM", %{user: user} do
      message =
        create_email(user, %{tier: :"1", subject: "Invoice due", snippet: "Pay $500 by Friday"})

      Nora.LLM.MockProvider
      |> expect(:chat, fn prompt, _opts ->
        assert prompt =~ "action items"
        {:ok, ~s([{"title": "Pay invoice of $500", "due_date": "2026-03-10"}])}
      end)

      assert {:ok, items} = ActionItems.extract(user, message)
      assert length(items) == 1
      assert hd(items)["title"] == "Pay invoice of $500"
    end

    test "extracts action items from a Tier 2 email", %{user: user} do
      message =
        create_email(user, %{tier: :"2", subject: "Meeting prep", snippet: "Prepare slides"})

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok, ~s([{"title": "Prepare meeting slides"}])}
      end)

      assert {:ok, items} = ActionItems.extract(user, message)
      assert length(items) == 1
    end

    test "skips Tier 3 emails — no LLM call", %{user: user} do
      message = create_email(user, %{tier: :"3", subject: "Newsletter"})

      # No LLM mock expectation — proves LLM is not called
      assert {:ok, []} = ActionItems.extract(user, message)
    end

    test "skips ignored emails", %{user: user} do
      message = create_email(user, %{tier: :ignored, subject: "Spam"})

      assert {:ok, []} = ActionItems.extract(user, message)
    end

    test "returns empty list when LLM finds no action items", %{user: user} do
      message = create_email(user, %{tier: :"1", subject: "FYI"})

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok, "[]"}
      end)

      assert {:ok, []} = ActionItems.extract(user, message)
    end

    test "handles LLM failure gracefully", %{user: user} do
      message = create_email(user, %{tier: :"1", subject: "Important"})

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:error, :api_timeout}
      end)

      assert {:error, :api_timeout} = ActionItems.extract(user, message)
    end

    test "updates the message with extracted action items", %{user: user} do
      message = create_email(user, %{tier: :"1", subject: "Action needed"})

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok, ~s([{"title": "Follow up with client"}])}
      end)

      assert {:ok, _items} = ActionItems.extract(user, message)

      updated = Email.get_message(message.id)
      assert updated.action_items["items"] == [%{"title" => "Follow up with client"}]
    end

    test "detects bills and marks them as shared data", %{user: user} do
      message =
        create_email(user, %{
          tier: :"1",
          subject: "Electricity Bill",
          snippet: "Your bill of $150 is due"
        })

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok,
         ~s([{"title": "Pay electricity bill $150", "is_bill": true, "due_date": "2026-03-15"}])}
      end)

      assert {:ok, items} = ActionItems.extract(user, message)
      assert hd(items)["is_bill"] == true

      updated = Email.get_message(message.id)
      assert updated.action_items["is_bill"] == true
    end
  end
end
