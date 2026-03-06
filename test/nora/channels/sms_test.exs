defmodule Nora.Channels.SMSTest do
  use ExUnit.Case, async: true

  import Mox

  alias Nora.Channels.SMS

  setup :verify_on_exit!

  describe "send_message/3" do
    test "delegates to the configured provider" do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn "+15551234567", "Hello!", [] ->
        {:ok, %{sid: "SM123", status: "queued"}}
      end)

      assert {:ok, %{sid: "SM123"}} = SMS.send_message("+15551234567", "Hello!")
    end

    test "passes options through to the provider" do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn "+15551234567", "Hello!", [from: "+19998887777"] ->
        {:ok, %{sid: "SM456", status: "queued"}}
      end)

      assert {:ok, _} = SMS.send_message("+15551234567", "Hello!", from: "+19998887777")
    end
  end

  describe "validate_signature/3" do
    test "delegates to the configured provider" do
      Nora.Channels.MockSMS
      |> expect(:validate_signature, fn %{"Body" => "Hi"}, "sig123", "https://example.com" ->
        true
      end)

      assert SMS.validate_signature(%{"Body" => "Hi"}, "sig123", "https://example.com")
    end
  end
end
