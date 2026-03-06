defmodule Nora.Tasks.AsanaAPIClientTest do
  use ExUnit.Case, async: true

  alias Nora.Tasks.AsanaAPIClient

  describe "module implementation" do
    test "implements AsanaAPI behaviour callbacks" do
      behaviours =
        AsanaAPIClient.__info__(:attributes)
        |> Keyword.get_values(:behaviour)
        |> List.flatten()

      assert Nora.Tasks.AsanaAPI in behaviours
    end
  end
end
