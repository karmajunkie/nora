defmodule NoraWeb.Webhooks.TwilioController do
  @moduledoc """
  Webhook controller for inbound Twilio SMS messages.

  Receives POST requests from Twilio when a user texts the assistant's
  phone number. Validates the request signature, identifies the user by
  phone number, routes through the Orchestrator, persists conversations,
  and returns a TwiML response.
  """

  use NoraWeb, :controller

  alias Nora.Accounts
  alias Nora.Channels.SMS
  alias Nora.Config
  alias Nora.Conversations
  alias Nora.Orchestrator.Orchestrator

  @doc """
  Handle an inbound SMS from Twilio.

  Validates the Twilio signature, looks up the user by phone number,
  processes the message through the Orchestrator, persists both inbound
  and outbound conversation records, and returns TwiML XML.
  """
  @spec create(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create(conn, %{"Body" => body, "From" => from} = params) do
    signature = get_twilio_signature(conn)
    url = webhook_url(conn)

    if SMS.validate_signature(params, signature, url) do
      process_inbound(conn, from, body)
    else
      conn
      |> put_status(403)
      |> text("Forbidden")
    end
  end

  def create(conn, _params) do
    conn
    |> put_status(400)
    |> text("Bad Request")
  end

  defp process_inbound(conn, from, body) do
    case Accounts.get_user_by_phone(from) do
      nil ->
        reply =
          "#{Config.assistant_name()} here — I don't recognize this number. " <>
            "Please register at the web dashboard first."

        conn
        |> put_resp_content_type("text/xml")
        |> send_resp(200, twiml_response(reply))

      user ->
        {:ok, response} = Orchestrator.process_message(user.id, body, :sms)

        persist_conversations(user.id, body, response)

        conn
        |> put_resp_content_type("text/xml")
        |> send_resp(200, twiml_response(response.text))
    end
  end

  defp persist_conversations(user_id, inbound_text, response) do
    Conversations.create_conversation(%{
      user_id: user_id,
      channel: :sms,
      direction: :inbound,
      content: inbound_text,
      intent: serialize_intent(response.intent)
    })

    Conversations.create_conversation(%{
      user_id: user_id,
      channel: :sms,
      direction: :outbound,
      content: response.text
    })
  end

  defp serialize_intent(nil), do: nil

  defp serialize_intent(intent) do
    %{
      domain: intent.domain,
      action: intent.action,
      entities: intent.entities,
      confidence: intent.confidence
    }
  end

  defp twiml_response(message) do
    """
    <?xml version="1.0" encoding="UTF-8"?>
    <Response>
      <Message>#{xml_escape(message)}</Message>
    </Response>
    """
  end

  defp xml_escape(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
    |> String.replace("'", "&apos;")
  end

  defp get_twilio_signature(conn) do
    conn
    |> get_req_header("x-twilio-signature")
    |> List.first("")
  end

  defp webhook_url(conn) do
    NoraWeb.Endpoint.url() <> conn.request_path
  end
end
