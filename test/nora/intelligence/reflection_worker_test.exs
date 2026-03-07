defmodule Nora.Intelligence.ReflectionWorkerTest do
  use Nora.DataCase
  use Oban.Testing, repo: Nora.Repo

  import Mox

  alias Nora.Conversations
  alias Nora.Intelligence.ReflectionWorker
  alias Nora.Preferences

  setup :verify_on_exit!

  setup do
    user = Nora.AccountsFixtures.user_fixture()
    %{user: user}
  end

  describe "perform/1" do
    test "batches recent conversations and asks LLM for insights", %{user: user} do
      # Create some recent conversations
      for msg <- ["Schedule dentist appointment", "Order pizza tonight", "Cancel gym membership"] do
        Conversations.create_conversation(%{
          user_id: user.id,
          channel: :web,
          direction: :inbound,
          content: msg
        })
      end

      llm_response =
        Jason.encode!([
          %{
            "category" => "health",
            "key" => "regular_dentist",
            "value" => "Schedules regular dentist appointments",
            "confidence" => 0.4
          }
        ])

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok, llm_response}
      end)

      assert :ok = perform_job(ReflectionWorker, %{"user_id" => user.id})

      prefs = Preferences.list_preferences(user.id, "health")
      assert length(prefs) == 1
      pref = hd(prefs)
      assert pref.key == "regular_dentist"
      assert pref.source == "pattern"
    end

    test "skips when no conversations exist", %{user: user} do
      assert :ok = perform_job(ReflectionWorker, %{"user_id" => user.id})
      prefs = Preferences.list_preferences(user.id)
      assert prefs == []
    end

    test "handles LLM failure gracefully", %{user: user} do
      Conversations.create_conversation(%{
        user_id: user.id,
        channel: :web,
        direction: :inbound,
        content: "Some message"
      })

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:error, :rate_limited}
      end)

      assert :ok = perform_job(ReflectionWorker, %{"user_id" => user.id})
      prefs = Preferences.list_preferences(user.id)
      assert prefs == []
    end
  end
end
