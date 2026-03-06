defmodule NoraWeb.Webhooks.TwilioControllerTest do
  use NoraWeb.ConnCase

  import Mox

  alias Nora.AccountsFixtures
  alias Nora.Channels.SMS
  alias Nora.Conversations
  alias Nora.Orchestrator.Intent

  setup :verify_on_exit!

  setup do
    user = AccountsFixtures.user_fixture(%{phone_number: "+15559876543"})

    # Allow the globally supervised Orchestrator to use Mox expectations
    orchestrator_pid = GenServer.whereis(Nora.Orchestrator.Orchestrator)
    Mox.allow(Nora.LLM.MockProvider, self(), orchestrator_pid)

    %{user: user}
  end

  defp twilio_params(from, body) do
    %{
      "Body" => body,
      "From" => from,
      "To" => "+15550001111",
      "MessageSid" => "SM" <> Base.encode16(:crypto.strong_rand_bytes(16)),
      "AccountSid" => "AC" <> Base.encode16(:crypto.strong_rand_bytes(16))
    }
  end

  describe "POST /webhooks/twilio" do
    test "processes a valid inbound SMS and returns TwiML", %{conn: conn, user: user} do
      intent = %Intent{domain: :general, action: :chat, confidence: 0.9}

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)
      |> expect(:chat, fn _text, _opts -> {:ok, "Hello from Nora!"} end)

      Nora.Channels.MockSMS
      |> expect(:validate_signature, fn _params, _sig, _url -> true end)

      params = twilio_params(user.phone_number, "Hi there")

      conn =
        conn
        |> put_req_header("x-twilio-signature", "valid_signature")
        |> post("/webhooks/twilio", params)

      assert response(conn, 200) =~ "<Response>"
      assert response(conn, 200) =~ "<Message>"
      assert response(conn, 200) =~ "Hello from Nora!"
      assert get_resp_header(conn, "content-type") |> List.first() =~ "text/xml"
    end

    test "identifies user by phone number", %{conn: conn, user: user} do
      intent = %Intent{domain: :general, action: :chat, confidence: 0.8}

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)
      |> expect(:chat, fn _text, _opts -> {:ok, "Response"} end)

      Nora.Channels.MockSMS
      |> expect(:validate_signature, fn _params, _sig, _url -> true end)

      params = twilio_params(user.phone_number, "Test")

      conn
      |> put_req_header("x-twilio-signature", "valid_signature")
      |> post("/webhooks/twilio", params)

      conversations = Conversations.list_conversations_for_user(user.id)
      assert length(conversations) == 2

      inbound = Enum.find(conversations, &(&1.direction == :inbound))
      assert inbound.user_id == user.id
    end

    test "persists inbound and outbound conversations with channel :sms", %{
      conn: conn,
      user: user
    } do
      intent = %Intent{domain: :calendar, action: :query, confidence: 0.9}

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)
      |> expect(:chat, fn _text, _opts -> {:ok, "Your calendar looks clear."} end)

      Nora.Channels.MockSMS
      |> expect(:validate_signature, fn _params, _sig, _url -> true end)

      params = twilio_params(user.phone_number, "What's on my calendar?")

      conn
      |> put_req_header("x-twilio-signature", "valid_signature")
      |> post("/webhooks/twilio", params)

      conversations = Conversations.list_conversations_for_user(user.id)
      assert length(conversations) == 2

      inbound = Enum.find(conversations, &(&1.direction == :inbound))
      outbound = Enum.find(conversations, &(&1.direction == :outbound))

      assert inbound.content == "What's on my calendar?"
      assert inbound.channel == :sms
      assert inbound.direction == :inbound

      assert outbound.content == "Your calendar looks clear."
      assert outbound.channel == :sms
      assert outbound.direction == :outbound
    end

    test "handles unknown phone numbers gracefully", %{conn: conn} do
      Nora.Channels.MockSMS
      |> expect(:validate_signature, fn _params, _sig, _url -> true end)

      params = twilio_params("+15550000000", "Hello")

      conn =
        conn
        |> put_req_header("x-twilio-signature", "valid_signature")
        |> post("/webhooks/twilio", params)

      assert response(conn, 200) =~ "<Response>"
      assert response(conn, 200) =~ "don&apos;t recognize this number"
    end

    test "rejects forged requests with invalid signature", %{conn: conn, user: user} do
      Nora.Channels.MockSMS
      |> expect(:validate_signature, fn _params, _sig, _url -> false end)

      params = twilio_params(user.phone_number, "Hello")

      conn =
        conn
        |> put_req_header("x-twilio-signature", "forged_signature")
        |> post("/webhooks/twilio", params)

      assert response(conn, 403) =~ "Forbidden"
    end

    test "returns 400 for missing Body/From params", %{conn: conn} do
      Nora.Channels.MockSMS
      |> stub(:validate_signature, fn _params, _sig, _url -> true end)

      conn =
        conn
        |> put_req_header("x-twilio-signature", "valid_signature")
        |> post("/webhooks/twilio", %{"AccountSid" => "AC123"})

      assert response(conn, 400) =~ "Bad Request"
    end

    test "outbound send_message works via facade" do
      Nora.Channels.MockSMS
      |> expect(:send_message, fn "+15559876543", "Reminder: meeting at 3pm", [] ->
        {:ok, %{sid: "SM789", status: "queued"}}
      end)

      assert {:ok, %{sid: "SM789"}} =
               SMS.send_message("+15559876543", "Reminder: meeting at 3pm")
    end
  end
end
