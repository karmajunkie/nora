defmodule Nora.Intelligence.PatternWorkerTest do
  use Nora.DataCase
  use Oban.Testing, repo: Nora.Repo

  import Mox

  alias Nora.Intelligence.LearningEvent
  alias Nora.Intelligence.PatternWorker
  alias Nora.Preferences

  setup :verify_on_exit!

  setup do
    user = Nora.AccountsFixtures.user_fixture()
    %{user: user}
  end

  describe "perform/1" do
    test "analyzes learning events and creates pattern preferences via LLM", %{user: user} do
      # Create several learning events showing a pattern
      for _ <- 1..5 do
        Repo.insert!(%LearningEvent{
          user_id: user.id,
          event_type: "approval_approved",
          domain: "meals",
          payload: Jason.encode!(%{action_type: "order_takeout"})
        })
      end

      llm_response =
        Jason.encode!([
          %{
            "category" => "meals",
            "key" => "friday_takeout",
            "value" => "Orders takeout on Fridays",
            "confidence" => 0.6
          }
        ])

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:ok, llm_response}
      end)

      assert :ok = perform_job(PatternWorker, %{"user_id" => user.id})

      prefs = Preferences.list_preferences(user.id, "meals")
      assert length(prefs) == 1
      pref = hd(prefs)
      assert pref.key == "friday_takeout"
      assert pref.source == "pattern"
      assert_in_delta pref.confidence, 0.6, 0.01
    end

    test "skips when no learning events exist", %{user: user} do
      assert :ok = perform_job(PatternWorker, %{"user_id" => user.id})

      prefs = Preferences.list_preferences(user.id)
      assert prefs == []
    end

    test "handles LLM errors gracefully", %{user: user} do
      Repo.insert!(%LearningEvent{
        user_id: user.id,
        event_type: "approval_approved",
        domain: "meals",
        payload: "{}"
      })

      Nora.LLM.MockProvider
      |> expect(:chat, fn _prompt, _opts ->
        {:error, :timeout}
      end)

      assert :ok = perform_job(PatternWorker, %{"user_id" => user.id})

      prefs = Preferences.list_preferences(user.id)
      assert prefs == []
    end
  end
end
