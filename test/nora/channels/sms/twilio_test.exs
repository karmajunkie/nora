defmodule Nora.Channels.SMS.TwilioTest do
  use ExUnit.Case, async: true

  alias Nora.Channels.SMS.Twilio

  describe "validate_signature/3" do
    setup do
      # Use a known auth token for signature testing
      Application.put_env(:nora, :twilio_auth_token, "test_auth_token_12345")

      on_exit(fn ->
        Application.delete_env(:nora, :twilio_auth_token)
      end)

      :ok
    end

    test "returns true for a valid signature" do
      url = "https://example.com/webhooks/twilio"
      params = %{"Body" => "Hello", "From" => "+15551234567"}

      # Compute expected signature the same way Twilio does
      data_string =
        params
        |> Enum.sort_by(fn {key, _} -> key end)
        |> Enum.reduce(url, fn {key, value}, acc -> acc <> key <> value end)

      expected_signature =
        :crypto.mac(:hmac, :sha, "test_auth_token_12345", data_string)
        |> Base.encode64()

      assert Twilio.validate_signature(params, expected_signature, url)
    end

    test "returns false for an invalid signature" do
      url = "https://example.com/webhooks/twilio"
      params = %{"Body" => "Hello", "From" => "+15551234567"}

      refute Twilio.validate_signature(params, "invalid_signature", url)
    end

    test "returns false for tampered params" do
      url = "https://example.com/webhooks/twilio"
      original_params = %{"Body" => "Hello", "From" => "+15551234567"}

      # Compute signature for original params
      data_string =
        original_params
        |> Enum.sort_by(fn {key, _} -> key end)
        |> Enum.reduce(url, fn {key, value}, acc -> acc <> key <> value end)

      signature =
        :crypto.mac(:hmac, :sha, "test_auth_token_12345", data_string)
        |> Base.encode64()

      # Tamper with params
      tampered_params = %{"Body" => "Tampered", "From" => "+15551234567"}

      refute Twilio.validate_signature(tampered_params, signature, url)
    end
  end
end
