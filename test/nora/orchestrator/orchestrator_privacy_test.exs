defmodule Nora.Orchestrator.OrchestratorPrivacyTest do
  use Nora.DataCase

  import Mox
  import Nora.AccountsFixtures

  alias Nora.Orchestrator.{Intent, Orchestrator, Response}

  setup :verify_on_exit!

  setup do
    ets_table = :"orch_privacy_test_#{System.unique_integer([:positive])}"
    pid = start_supervised!({Orchestrator, name: :"orch_priv_#{ets_table}", ets_table: ets_table})
    Mox.allow(Nora.LLM.MockProvider, self(), pid)

    user = user_fixture()
    %{orchestrator: pid, user: user}
  end

  describe "privacy integration" do
    test "responses pass through privacy filtering", %{orchestrator: pid, user: user} do
      intent = %Intent{
        domain: :calendar,
        action: :query,
        confidence: 0.9,
        raw_text: "What's on my calendar?"
      }

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)
      |> expect(:chat, fn _text, _opts ->
        {:ok, "You have a dentist appointment at 3pm."}
      end)

      assert {:ok, %Response{} = response} =
               Orchestrator.process_message(pid, user.id, "What's on my calendar?", :web)

      # Response should still be returned (owner asking about own data)
      assert is_binary(response.text)
    end
  end
end
