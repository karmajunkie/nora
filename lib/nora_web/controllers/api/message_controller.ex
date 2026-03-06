defmodule NoraWeb.API.MessageController do
  @moduledoc """
  API controller for processing messages from the iPhone Shortcut.

  Accepts JSON `{"text": "..."}` with Bearer token authentication,
  routes through the Orchestrator, persists conversation records,
  and returns the assistant's response.
  """

  use NoraWeb, :controller

  alias Nora.Conversations
  alias Nora.Orchestrator.Orchestrator

  @doc """
  Process an inbound text message.

  Expects JSON body with a `"text"` key. Returns the assistant's
  response and parsed intent as JSON.
  """
  @spec create(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create(conn, %{"text" => text}) when is_binary(text) and byte_size(text) > 0 do
    user = conn.assigns.api_user

    {:ok, response} = Orchestrator.process_message(user.id, text, :api)

    persist_conversations(user.id, text, response)

    conn
    |> put_status(200)
    |> json(%{
      response: response.text,
      intent: serialize_intent(response.intent)
    })
  end

  def create(conn, _params) do
    conn
    |> put_status(422)
    |> json(%{error: "missing_text"})
  end

  defp persist_conversations(user_id, inbound_text, response) do
    Conversations.create_conversation(%{
      user_id: user_id,
      channel: :api,
      direction: :inbound,
      content: inbound_text,
      intent: serialize_intent(response.intent)
    })

    Conversations.create_conversation(%{
      user_id: user_id,
      channel: :api,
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
end
