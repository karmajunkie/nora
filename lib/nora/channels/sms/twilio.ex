defmodule Nora.Channels.SMS.Twilio do
  @moduledoc """
  Twilio implementation of the SMS provider behaviour.

  Sends SMS messages via the Twilio REST API using `Req` and validates
  inbound webhook signatures using HMAC-SHA1.
  """

  @behaviour Nora.Channels.SMSProvider

  require Logger

  @twilio_api_base "https://api.twilio.com/2010-04-01"

  @doc """
  Send an SMS message via the Twilio REST API.

  Uses the configured Twilio Account SID, Auth Token, and From number
  to send a message to the given phone number.
  """
  @impl true
  @spec send_message(String.t(), String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def send_message(to, body, opts \\ []) do
    config = twilio_config()
    from = Keyword.get(opts, :from, config.from_number)

    url = "#{@twilio_api_base}/Accounts/#{config.account_sid}/Messages.json"

    case Req.post(url,
           form: [To: to, From: from, Body: body],
           auth: {:basic, "#{config.account_sid}:#{config.auth_token}"}
         ) do
      {:ok, %Req.Response{status: status, body: resp_body}} when status in 200..299 ->
        {:ok, %{sid: resp_body["sid"], status: resp_body["status"]}}

      {:ok, %Req.Response{status: status, body: resp_body}} ->
        Logger.error("Twilio API error: status=#{status} body=#{inspect(resp_body)}")
        {:error, {:twilio_error, status, resp_body}}

      {:error, reason} ->
        Logger.error("Twilio API request failed: #{inspect(reason)}")
        {:error, {:request_failed, reason}}
    end
  end

  @doc """
  Validate a Twilio webhook request signature.

  Computes the expected HMAC-SHA1 signature from the auth token,
  webhook URL, and sorted POST parameters, then compares it to
  the `X-Twilio-Signature` header value.
  """
  @impl true
  @spec validate_signature(map(), String.t(), String.t()) :: boolean()
  def validate_signature(params, signature, url) do
    auth_token = twilio_config().auth_token

    data_string =
      params
      |> Enum.sort_by(fn {key, _val} -> key end)
      |> Enum.reduce(url, fn {key, value}, acc -> acc <> key <> value end)

    expected =
      :crypto.mac(:hmac, :sha, auth_token, data_string)
      |> Base.encode64()

    Plug.Crypto.secure_compare(expected, signature)
  end

  defp twilio_config do
    %{
      account_sid: Application.get_env(:nora, :twilio_account_sid),
      auth_token: Application.get_env(:nora, :twilio_auth_token),
      from_number: Application.get_env(:nora, :twilio_phone_number)
    }
  end
end
