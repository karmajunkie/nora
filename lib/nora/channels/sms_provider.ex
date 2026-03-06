defmodule Nora.Channels.SMSProvider do
  @moduledoc """
  Behaviour defining the SMS provider interface.

  All SMS providers (Twilio, Mock) must implement this behaviour.
  The system routes through `Nora.Channels.SMS` which delegates
  to the configured provider module.
  """

  @doc """
  Send an SMS message to the given phone number.

  The `to` parameter is the recipient's phone number in E.164 format.
  The `body` is the message text. Options may include provider-specific
  settings such as `:from` phone number override.
  """
  @callback send_message(to :: String.t(), body :: String.t(), opts :: keyword()) ::
              {:ok, map()} | {:error, term()}

  @doc """
  Validate an incoming webhook request signature.

  Used to verify that an inbound webhook request actually came from
  the SMS provider, preventing spoofed requests. The `params` are the
  request parameters, `signature` is the provider-supplied signature
  header, and `url` is the full webhook URL.
  """
  @callback validate_signature(
              params :: map(),
              signature :: String.t(),
              url :: String.t()
            ) :: boolean()
end
