require "test_helper"
require "test_helpers/llm_server_helper"

# Every request goes through the real RubyLLM stack to a local server
class Vectorsearch::ServiceTest < ActiveSupport::TestCase
  include LlmServerHelper

  # provider => a model of the registry, the path and the header carrying the key
  EXPECTED = {
    "openai" => { model: "gpt-6-luna", path: "/v1/responses", header: "authorization" },
    "anthropic" => { model: "claude-opus-5", path: "/v1/v1/messages", header: "x-api-key" },
    "gemini" => { model: "gemini-3.8-flash", path: "/v1/models/%s:generateContent", header: "x-goog-api-key" },
    "mistral" => { model: "mistral-medium-3", path: "/v1/chat/completions", header: "authorization" },
    "deepseek" => { model: "deepseek-v4-pro", path: "/v1/chat/completions", header: "authorization" },
    "xai" => { model: "grok-4.6", path: "/v1/responses", header: "authorization" },
    "openrouter" => { model: "anthropic/claude-sonnet-5", path: "/v1/chat/completions", header: "authorization" },
    "ollama_cloud" => { model: "glm-5.3", path: "/v1/chat/completions", header: "authorization" },
    "openai_compatible" => { model: "gpt-4o", path: "/v1/chat/completions", header: "authorization" }
  }.freeze

  EXPECTED.each do |provider, expected|
    [ expected[:model], "unknown-model" ].each do |model|
      test "#{provider} #{model}: chat with the MCP tools" do
        configure(provider, model)
        requests = with_service(provider, tool_call(provider), answer(provider, "Ecco i progetti")) do
          Vectorsearch.new(users(:one).id).send_message("progetti?")
        end

        assert_equal "Ecco i progetti", Vectorsearch.new(users(:one).id).messages.last[:content]
        assert_equal 2, requests.size
        requests.each { |request| assert_request(request, expected, model) }
        assert_includes requests.first.body["tools"].to_json, "tasks_create"
        # the result of the tool goes back to the model
        assert_operator requests.last.body.to_json.scan("prjs").size, :>, requests.first.body.to_json.scan("prjs").size
      end

      test "#{provider} #{model}: json answer, also inside a code block" do
        configure(provider, model)
        data = nil
        requests = with_service(provider, answer(provider, "Ecco:\n```json\n{\"name\": \"Acme\"}\n```")) do
          data = Vectorsearch.ask(instructions: "Answer with JSON", content: "Acme", json: true)
        end

        assert_equal({ "name" => "Acme" }, data)
        assert_request(requests.first, expected, model)
        assert_equal provider == "openai", requests.first.body.to_json.include?("json_object")
      end

      test "#{provider} #{model}: image without text" do
        configure(provider, model)
        image = Rack::Test::UploadedFile.new(file_fixture("image.png"), "image/png")
        requests = with_service(provider, answer(provider, "{}")) do
          Vectorsearch.ask(instructions: "Answer with JSON", content: nil, image: image, json: true)
        end

        assert_request(requests.first, expected, model)
        assert_includes requests.first.body.to_json, Base64.strict_encode64(file_fixture("image.png").binread)
        assert_not_includes requests.first.body.to_json, "null"
      end
    end
  end

  test "the default OpenAI request does not change" do
    Setting.set("vectorsearch_openai_key", "sk-test")
    requests = with_service("openai", answer("openai", "{}")) do
      Vectorsearch.ask(instructions: "Answer with JSON", content: "ciao", json: true)
    end

    assert_equal({
      "model" => "gpt-6-luna", "input" => [ { "role" => "user", "content" => "ciao" } ], "instructions" => "Answer with JSON",
      "stream" => false, "store" => false, "include" => [ "reasoning.encrypted_content" ], "temperature" => 0.25,
      "reasoning" => { "effort" => "none" }, "text" => { "format" => { "type" => "json_object" } }
    }, requests.first.body)
  end

  test "reasoning is turned off and the temperature sent only where the model accepts it" do
    {
      [ "openai", "gpt-6-luna" ] => [ true, true ],
      [ "openai", "gpt-6.1-sol" ] => [ false, false ],
      [ "openai", "gpt-4o" ] => [ false, true ],
      [ "anthropic", "claude-sonnet-5" ] => [ true, false ],
      [ "anthropic", "claude-opus-5" ] => [ false, false ],
      [ "anthropic", "claude-sonnet-4-6" ] => [ true, true ],
      [ "gemini", "gemini-3.8-flash" ] => [ false, false ],
      [ "mistral", "mistral-medium-3" ] => [ true, true ],
      [ "mistral", "mistral-large-4" ] => [ false, true ],
      [ "deepseek", "deepseek-v4-pro" ] => [ true, true ],
      [ "xai", "grok-4.6" ] => [ false, true ],
      [ "ollama_cloud", "kimi-k3" ] => [ true, false ],
      [ "openai_compatible", "unknown-model" ] => [ false, false ]
    }.each do |(provider, model), expected|
      configure(provider, model)
      chat = Vectorsearch.chat(temperature: 0.7)
      assert_equal expected, [ chat.thinking.present?, chat.temperature.present? ], "#{provider} #{model}"
    end
  end

  test "only the Anthropic models missing from the registry get an output limit" do
    configure("anthropic", "unknown-model")
    assert_equal 32_000, Vectorsearch.chat(temperature: 0.7).max_output_tokens

    configure("anthropic", "claude-opus-5")
    assert_nil Vectorsearch.chat(temperature: 0.7).max_output_tokens
  end

  test "suggests the models of each provider" do
    (Vectorsearch::Service::PROVIDERS.keys - [ "openai_compatible" ]).each do |provider|
      assert_not_empty Vectorsearch::Service.suggested_models(provider), provider
    end
    assert_equal Vectorsearch::CHAT_MODEL, Vectorsearch::Service.suggested_models("openai").first
    assert_empty Vectorsearch::Service.suggested_models("openai_compatible")
  end

  test "cleans the URL" do
    [ " https://ai.example.com/v1/ ", "https://ai.example.com/v1/chat/completions", "https://ai.example.com/v1/chat/completions/" ].each do |url|
      service = Vectorsearch::Service.new
      assert service.update(provider: "openai_compatible", api_base: url, api_key: "sk", model: "m"), url
      assert_equal "https://ai.example.com/v1", Vectorsearch::Service.current.api_base
    end
  end

  test "refuses a URL that is not http" do
    [ nil, "ai.example.com/v1", "ftp://ai.example.com", "javascript:alert(1)", "https://", "https://a b" ].each do |url|
      service = Vectorsearch::Service.new
      assert_not service.update(provider: "openai_compatible", api_base: url, api_key: "sk", model: "m"), url.inspect
      assert service.errors.include?(:api_base)
    end
  end

  private

  def configure(provider, model)
    service = Vectorsearch::Service.current
    assert service.update(provider: provider, api_base: "http://127.0.0.1:1/v1", api_key: "sk-#{provider}", model: model), service.errors.full_messages.to_s
  end

  # Runs the block with the address of the provider replaced by the local server
  def with_service(provider, *bodies)
    option = "#{provider}_api_base"
    with_llm_server(*bodies) do |url|
      if provider == "openai_compatible"
        Setting.set("vectorsearch_api_base", url)
        yield
      else
        begin
          RubyLLM.config.public_send("#{option}=", url)
          yield
        ensure
          RubyLLM.config.public_send("#{option}=", nil)
        end
      end
    end
  end

  def assert_request(request, expected, model)
    assert_equal format(expected[:path], model), request.path
    assert_equal model, request.body["model"] unless expected[:path].include?("%s")
    assert_equal Setting.get("vectorsearch_openai_key"), request.headers[expected[:header]].delete_prefix("Bearer ")
  end

  def answer(provider, text)
    case provider
    when "openai", "xai"
      { status: "completed", output: [ { type: "message", role: "assistant", content: [ { type: "output_text", text: text } ] } ] }
    when "anthropic"
      { role: "assistant", stop_reason: "end_turn", content: [ { type: "text", text: text } ] }
    when "gemini"
      { candidates: [ { finishReason: "STOP", content: { role: "model", parts: [ { text: text } ] } } ] }
    else
      { choices: [ { finish_reason: "stop", message: { role: "assistant", content: text } } ] }
    end
  end

  def tool_call(provider)
    case provider
    when "openai", "xai"
      { status: "completed", output: [ { type: "function_call", id: "fc_1", call_id: "call_1", name: "prjs", arguments: "{}" } ] }
    when "anthropic"
      { role: "assistant", stop_reason: "tool_use", content: [ { type: "tool_use", id: "call_1", name: "prjs", input: {} } ] }
    when "gemini"
      { candidates: [ { finishReason: "STOP", content: { role: "model", parts: [ { functionCall: { name: "prjs", args: {} } } ] } } ] }
    else
      { choices: [ { finish_reason: "tool_calls", message: { role: "assistant", content: nil, tool_calls: [ { id: "call_1", type: "function", function: { name: "prjs", arguments: "{}" } } ] } } ] }
    end
  end
end
