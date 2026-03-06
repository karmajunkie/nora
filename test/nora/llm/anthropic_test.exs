defmodule Nora.LLM.AnthropicTest do
  use ExUnit.Case, async: true

  alias Nora.LLM.Anthropic
  alias Nora.Orchestrator.Intent

  defp build_req(adapter) do
    Req.new(adapter: adapter, retry: false)
  end

  describe "chat/2" do
    test "returns {:ok, text} on successful response" do
      adapter = fn request ->
        assert request.url.host == "api.anthropic.com"
        assert request.url.path == "/v1/messages"

        body = Jason.decode!(request.body)
        assert body["model"]
        assert is_list(body["messages"])

        response =
          Req.Response.json(%{
            "content" => [%{"type" => "text", "text" => "Hello! How can I help?"}],
            "role" => "assistant"
          })

        {request, response}
      end

      assert {:ok, "Hello! How can I help?"} =
               Anthropic.chat("Hi there", req: build_req(adapter))
    end

    test "uses personality system prompt from config" do
      adapter = fn request ->
        body = Jason.decode!(request.body)
        assert body["system"]
        assert is_binary(body["system"])

        response =
          Req.Response.json(%{
            "content" => [%{"type" => "text", "text" => "I'm Nora!"}],
            "role" => "assistant"
          })

        {request, response}
      end

      assert {:ok, _} = Anthropic.chat("Who are you?", req: build_req(adapter))
    end

    test "passes custom system_prompt when provided" do
      adapter = fn request ->
        body = Jason.decode!(request.body)
        assert body["system"] == "Be a pirate"

        response =
          Req.Response.json(%{
            "content" => [%{"type" => "text", "text" => "Arrr!"}],
            "role" => "assistant"
          })

        {request, response}
      end

      assert {:ok, "Arrr!"} =
               Anthropic.chat("Hi",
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
               Anthropic.chat("Hi", req: build_req(adapter))
    end

    test "returns {:error, reason} on network error" do
      adapter = fn request ->
        {request, %ArgumentError{message: "connection refused"}}
      end

      assert {:error, {:request_error, _}} =
               Anthropic.chat("Hi", req: build_req(adapter))
    end
  end

  describe "parse_intent/2" do
    test "returns {:ok, %Intent{}} on valid JSON response" do
      adapter = fn request ->
        body = Jason.decode!(request.body)
        assert body["system"]

        response =
          Req.Response.json(%{
            "content" => [
              %{
                "type" => "text",
                "text" =>
                  Jason.encode!(%{
                    "domain" => "calendar",
                    "action" => "create",
                    "entities" => %{"title" => "Dentist", "date" => "tomorrow"},
                    "confidence" => 0.92,
                    "context_needed" => false
                  })
              }
            ],
            "role" => "assistant"
          })

        {request, response}
      end

      assert {:ok, %Intent{} = intent} =
               Anthropic.parse_intent("Schedule dentist tomorrow", req: build_req(adapter))

      assert intent.domain == :calendar
      assert intent.action == :create
      assert intent.entities == %{"title" => "Dentist", "date" => "tomorrow"}
      assert intent.confidence == 0.92
      assert intent.context_needed == false
      assert intent.raw_text == "Schedule dentist tomorrow"
    end

    test "returns low confidence with context_needed for unknown intents" do
      adapter = fn request ->
        response =
          Req.Response.json(%{
            "content" => [
              %{
                "type" => "text",
                "text" =>
                  Jason.encode!(%{
                    "domain" => "unknown",
                    "action" => "unknown",
                    "entities" => %{},
                    "confidence" => 0.2,
                    "context_needed" => true
                  })
              }
            ],
            "role" => "assistant"
          })

        {request, response}
      end

      assert {:ok, %Intent{} = intent} =
               Anthropic.parse_intent("blargblarg", req: build_req(adapter))

      assert intent.domain == :unknown
      assert intent.confidence < 0.5
      assert intent.context_needed == true
    end

    test "returns {:error, reason} on API error" do
      adapter = fn request ->
        response = Req.Response.new(status: 429, body: "Rate limited")
        {request, response}
      end

      assert {:error, {:api_error, 429, _}} =
               Anthropic.parse_intent("Hello", req: build_req(adapter))
    end

    test "handles malformed JSON in LLM response gracefully" do
      adapter = fn request ->
        response =
          Req.Response.json(%{
            "content" => [%{"type" => "text", "text" => "not valid json {{{"}],
            "role" => "assistant"
          })

        {request, response}
      end

      assert {:error, {:parse_error, _}} =
               Anthropic.parse_intent("Hi", req: build_req(adapter))
    end

    test "handles missing fields in JSON response" do
      adapter = fn request ->
        response =
          Req.Response.json(%{
            "content" => [
              %{
                "type" => "text",
                "text" => Jason.encode!(%{"domain" => "calendar"})
              }
            ],
            "role" => "assistant"
          })

        {request, response}
      end

      assert {:ok, %Intent{} = intent} =
               Anthropic.parse_intent("Something", req: build_req(adapter))

      assert intent.domain == :calendar
      # Missing fields get defaults
      assert intent.action == :unknown
      assert intent.confidence == 0.0
    end
  end
end
