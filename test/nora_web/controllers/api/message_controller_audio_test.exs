defmodule NoraWeb.API.MessageControllerAudioTest do
  use NoraWeb.ConnCase

  import Mox

  alias Nora.AccountsFixtures
  alias Nora.Conversations
  alias Nora.Orchestrator.Intent

  setup :verify_on_exit!

  setup do
    user = AccountsFixtures.user_fixture()
    {:ok, token, user} = Nora.Accounts.generate_api_token(user)

    # Allow the globally supervised Orchestrator to use Mox expectations
    orchestrator_pid = GenServer.whereis(Nora.Orchestrator.Orchestrator)
    Mox.allow(Nora.LLM.MockProvider, self(), orchestrator_pid)

    %{user: user, token: token}
  end

  describe "POST /api/messages/audio" do
    test "transcribes audio and returns response", %{conn: conn, token: token} do
      intent = %Intent{domain: :general, action: :chat, confidence: 0.9}

      Nora.Channels.MockTranscription
      |> expect(:transcribe, fn _audio_data, _opts -> {:ok, "What is the weather?"} end)

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn "What is the weather?", _opts -> {:ok, intent} end)
      |> expect(:chat, fn "What is the weather?", _opts -> {:ok, "It's sunny today!"} end)

      # Create a temporary audio file for upload
      audio_upload = %Plug.Upload{
        path: create_temp_audio_file("fake wav data"),
        filename: "recording.wav",
        content_type: "audio/wav"
      }

      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> post("/api/messages/audio", %{"audio" => audio_upload})

      assert %{
               "response" => "It's sunny today!",
               "transcription" => "What is the weather?",
               "intent" => intent_json
             } = json_response(conn, 200)

      assert intent_json["domain"] == "general"
    end

    test "handles m4a audio format", %{conn: conn, token: token} do
      intent = %Intent{domain: :general, action: :chat, confidence: 0.9}

      Nora.Channels.MockTranscription
      |> expect(:transcribe, fn _audio_data, opts ->
        assert Keyword.get(opts, :format) == "m4a"
        {:ok, "Hello from m4a"}
      end)

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)
      |> expect(:chat, fn _text, _opts -> {:ok, "Hi!"} end)

      audio_upload = %Plug.Upload{
        path: create_temp_audio_file("fake m4a data"),
        filename: "recording.m4a",
        content_type: "audio/mp4"
      }

      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> post("/api/messages/audio", %{"audio" => audio_upload})

      assert json_response(conn, 200)["transcription"] == "Hello from m4a"
    end

    test "returns 422 when transcription fails", %{conn: conn, token: token} do
      Nora.Channels.MockTranscription
      |> expect(:transcribe, fn _audio_data, _opts -> {:error, :invalid_audio} end)

      audio_upload = %Plug.Upload{
        path: create_temp_audio_file("bad audio"),
        filename: "bad.wav",
        content_type: "audio/wav"
      }

      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> post("/api/messages/audio", %{"audio" => audio_upload})

      assert json_response(conn, 422)["error"] == "transcription_failed"
    end

    test "returns 422 when no audio file provided", %{conn: conn, token: token} do
      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token}")
        |> post("/api/messages/audio", %{})

      assert json_response(conn, 422)["error"] == "missing_audio"
    end

    test "returns 401 for invalid token", %{conn: conn} do
      conn =
        conn
        |> put_req_header("authorization", "Bearer invalid-token")
        |> post("/api/messages/audio", %{})

      assert json_response(conn, 401)["error"] == "invalid_token"
    end

    test "persists conversations after successful transcription", %{
      conn: conn,
      user: user,
      token: token
    } do
      intent = %Intent{domain: :general, action: :chat, confidence: 0.8}

      Nora.Channels.MockTranscription
      |> expect(:transcribe, fn _audio_data, _opts -> {:ok, "Test voice message"} end)

      Nora.LLM.MockProvider
      |> expect(:parse_intent, fn _text, _opts -> {:ok, intent} end)
      |> expect(:chat, fn _text, _opts -> {:ok, "Got it!"} end)

      audio_upload = %Plug.Upload{
        path: create_temp_audio_file("audio data"),
        filename: "message.wav",
        content_type: "audio/wav"
      }

      conn
      |> put_req_header("authorization", "Bearer #{token}")
      |> post("/api/messages/audio", %{"audio" => audio_upload})

      conversations = Conversations.list_conversations_for_user(user.id)
      assert length(conversations) == 2

      inbound = Enum.find(conversations, &(&1.direction == :inbound))
      outbound = Enum.find(conversations, &(&1.direction == :outbound))

      assert inbound.content == "Test voice message"
      assert inbound.channel == :api
      assert outbound.content == "Got it!"
    end
  end

  defp create_temp_audio_file(content) do
    path = Path.join(System.tmp_dir!(), "test_audio_#{System.unique_integer([:positive])}.wav")
    File.write!(path, content)
    on_exit(fn -> File.rm(path) end)
    path
  end
end
