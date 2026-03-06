defmodule Nora.LLM.ProviderTest do
  use ExUnit.Case, async: true

  alias Nora.LLM.Provider

  describe "behaviour" do
    test "defines chat/2 and parse_intent/2 callbacks" do
      callbacks = Provider.behaviour_info(:callbacks)

      assert {:chat, 2} in callbacks
      assert {:parse_intent, 2} in callbacks
    end
  end
end
