defmodule Nora.Channels.SMS do
  @moduledoc """
  Facade module for SMS provider access.

  Delegates all calls to the provider configured via
  `config :nora, :sms_provider`. This allows transparent
  swapping of providers (Twilio, Mock) without changing calling code.
  """

  alias Nora.Config

  @doc """
  Send an SMS message to the given phone number.

  Delegates to the configured SMS provider's `send_message/3` callback.
  """
  @spec send_message(String.t(), String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def send_message(to, body, opts \\ []) do
    Config.sms_provider().send_message(to, body, opts)
  end

  @doc """
  Validate an incoming webhook request signature.

  Delegates to the configured SMS provider's `validate_signature/3` callback.
  """
  @spec validate_signature(map(), String.t(), String.t()) :: boolean()
  def validate_signature(params, signature, url) do
    Config.sms_provider().validate_signature(params, signature, url)
  end
end
