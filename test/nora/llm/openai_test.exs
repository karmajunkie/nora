defmodule Nora.LLM.OpenAITest do
  use ExUnit.Case, async: true

  alias Nora.LLM.OpenAI
  alias Nora.Orchestrator.Intent

  defp build_req(adapter) do
    Req.new(adapter: adapter, retry: false)
  end

  describe "chat/2" do
    test "returns {:ok, text} on successful response" do
      adapter = fn request ->
        assert request.url.host == "api.openai.com"
        assert request.url.path == "/v1/chat/completions"

        body = Jason.decode!(request.body)
        assert body["model"]
        assert is_list(body["messages"])

        response =
          Req.Response.json(%{
            "choices" => [
              %{
                "message" => %{"role" => "assistant", "content" => "Hello! How can I help?"},
                "finish_reason" => "stop"
              }
            ]
          })

        {request, response}
      end

      assert {:ok, "Hello! How can I help?"} =
               OpenAI.chat("Hi there", req: build_req(adapter))
    end

    test "uses personality system prompt from config" do
      adapter = fn request ->
        body = Jason.decode!(request.body)
        messages = body["messages"]
        system_msg = Enum.find(messages, &(&1["role"] == "system"))
        assert system_msg
        assert is_binary(system_msg["content"])

        response =
          Req.Response.json(%{
            "choices" => [
              %{
                "message" => %{"role" => "assistant", "content" => "I'm Nora!"},
                "finish_reason" => "stop"
              }
            ]
          })

        {request, response}
      end

      assert {:ok, _} = OpenAI.chat("Who are you?", req: build_req(adapter))
    end

    test "passes custom system_prompt when provided" do
      adapter = fn request ->
        body = Jason.decode!(request.body)
        messages = body["messages"]
        system_msg = Enum.find(messages, &(&1["role"] == "system"))
        assert system_msg["content"] == "Be a pirate"

        response =
          Req.Response.json(%{
            "choices" => [
              %{
                "message" => %{"role" => "assistant", "content" => "Arrr!"},
                "finish_reason" => "stop"
              }
            ]
          })

        {request, response}
      end

      assert {:ok, "Arrr!"} =
               OpenAI.chat("Hi",
                 req: build_req(adapter),
                 system_prompt: "Be a pirate"
               )
    end

    test "returns {:error, reason} on API error" do
      adapter = fn request ->
        response = Req.Response.new(status: 500, body: "Internal Server Error")
        {request, response}
      end

      assert {:error, {:api_error, 500, _}} =
               OpenAI.chat("Hi", req: build_req(adapter))
    end

    test "returns {:error, reason} on network error" do
      adapter = fn request ->
        {request, %ArgumentError{message: "connection refused"}}
      end

      assert {:error, {:request_error, _}} =
               OpenAI.chat("Hi", req: build_req(adapter))
    end
  end

  describe "parse_intent/2" do
    test "returns {:ok, %Intent{}} on valid JSON response" do
      adapter = fn request ->
        response =
          Req.Response.json(%{
            "choices" => [
              %{
                "message" => %{
                  "role" => "assistant",
                  "content" =>
                    Jason.encode!(%{
                      "domain" => "tasks",
                      "action" => "create",
                      "entities" => %{"title" => "Buy milk"},
                      "confidence" => 0.88,
                      "context_needed" => false
                    })
                },
                "finish_reason" => "stop"
              }
            ]
          })

        {request, response}
      end

      assert {:ok, %Intent{} = intent} =
               OpenAI.parse_intent("Add buy milk to my todo list", req: build_req(adapter))

      assert intent.domain == :tasks
      assert intent.action == :create
      assert intent.entities == %{"title" => "Buy milk"}
      assert intent.confidence == 0.88
      assert intent.context_needed == false
      assert intent.raw_text == "Add buy milk to my todo list"
    end

    test "returns low confidence with context_needed for unknown intents" do
      adapter = fn request ->
        response =
          Req.Response.json(%{
            "choices" => [
              %{
                "message" => %{
                  "role" => "assistant",
                  "content" =>
                    Jason.encode!(%{
                      "domain" => "unknown",
                      "action" => "unknown",
                      "entities" => %{},
                      "confidence" => 0.15,
                      "context_needed" => true
                    })
                },
                "finish_reason" => "stop"
              }
            ]
          })

        {request, response}
      end

      assert {:ok, %Intent{} = intent} =
               OpenAI.parse_intent("xyzzy", req: build_req(adapter))

      assert intent.domain == :unknown
      assert intent.confidence < 0.5
      assert intent.context_needed == true
    end

    test "returns {:error, reason} on API error" do
      adapter = fn request ->
        response = Req.Response.new(status: 401, body: "Unauthorized")
        {request, response}
      end

      assert {:error, {:api_error, 401, _}} =
               OpenAI.parse_intent("Hello", req: build_req(adapter))
    end

    test "handles malformed JSON in LLM response gracefully" do
      adapter = fn request ->
        response =
          Req.Response.json(%{
            "choices" => [
              %{
                "message" => %{"role" => "assistant", "content" => "Sure! I'd love to help"},
                "finish_reason" => "stop"
              }
            ]
          })

        {request, response}
      end

      assert {:error, {:parse_error, _}} =
               OpenAI.parse_intent("Hi", req: build_req(adapter))
    end

    test "handles missing fields in JSON response" do
      adapter = fn request ->
        response =
          Req.Response.json(%{
            "choices" => [
              %{
                "message" => %{
                  "role" => "assistant",
                  "content" => Jason.encode!(%{"domain" => "meals"})
                },
                "finish_reason" => "stop"
              }
            ]
          })

        {request, response}
      end

      assert {:ok, %Intent{} = intent} =
               OpenAI.parse_intent("Something", req: build_req(adapter))

      assert intent.domain == :meals
      assert intent.action == :unknown
      assert intent.confidence == 0.0
    end
  end
end
