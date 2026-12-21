require "test_helper"

class VectorsearchTest < ActiveSupport::TestCase
  setup do
    Rails.cache.clear
    @user = users(:one)
    Setting.set("vectorsearch_openai_key", "sk-test")
  end

  # Replaces Vectorsearch.chat with a fake whose ask returns the given answer
  # (or raises it), so the chat loop is tested without network.
  def with_chat_answer(answer, on_ask: nil)
    fake_chat = Object.new
    attached_mcp = nil
    fake_chat.define_singleton_method(:with_mcp) do |server, **|
      attached_mcp = server
      fake_chat
    end
    fake_chat.define_singleton_method(:ask) do |_content|
      on_ask&.call(attached_mcp)
      answer.is_a?(Exception) ? raise(answer) : RubyLLM::Message.new(role: :assistant, content: answer)
    end
    %i[with_instructions with_tools add_message].each { |name| fake_chat.define_singleton_method(name) { |*, **| fake_chat } }

    original = Vectorsearch.method(:chat)
    Vectorsearch.define_singleton_method(:chat) { |**| fake_chat }
    yield
  ensure
    Vectorsearch.define_singleton_method(:chat, original)
  end

  test "the request turns reasoning off and loads tools from the MCP server" do
    mcp_client = Vectorsearch.mcp_client(@user)
    payload = Vectorsearch.chat(temperature: 0.7)
      .with_mcp(mcp_client)
      .tap { |chat| chat.add_message(role: :user, content: "ciao") }
      .render

    assert_equal Vectorsearch::CHAT_MODEL, payload[:model]
    assert_equal "none", payload.dig(:reasoning, :effort).to_s
    prjs = payload[:tools].find { |tool| tool[:name] == "prjs" }
    assert_equal "Query list of projects", prjs[:description]
    assert_equal "boolean", prjs.dig(:parameters, "properties", "archived", "type")

    tasks_create = payload[:tools].find { |tool| tool[:name] == "tasks_create" }
    assert_includes tasks_create[:description], "Propose"
  ensure
    mcp_client&.close
  end

  test "portal assistant writes through MCP create proposals confirmed by the user" do
    @user.update_policies([ "tasks_create" ])
    vectorsearch = Vectorsearch.new(@user.id)

    assert_no_difference "Task.count" do
      with_chat_answer(
        "Ti propongo di creare il task.",
        on_ask: ->(mcp_client) { mcp_client.call(:tasks_create, user_id: @user.id, title: "Task from portal MCP") }
      ) do
        vectorsearch.send_message("Crea un task")
      end
    end

    last_message = Vectorsearch.new(@user.id).messages.last
    assert_equal "Ti propongo di creare il task.", last_message[:content]
    assert_equal 1, last_message[:actions].size

    assert_difference "Task.count", 1 do
      assert Vectorsearch.new(@user.id).confirm_action(last_message[:actions].first[:id])
    end
    assert_equal "Task from portal MCP", Task.last.title
  end

  test "MCP transport rejects an invalid API key" do
    transport = Mcp::Transport.new(api_key: "invalid_key")

    assert_raises(RubyLLM::UnauthorizedError) do
      transport.request({ jsonrpc: "2.0", id: 1, method: "ping" }, version: "2025-11-25")
    end
  end

  test "a failing tool function answers the model with the error" do
    query_tool = VectorsearchTools::QueryDatabaseTool.new(@user)
    query_tool.define_singleton_method(:prjs) { |_data| raise "boom" }
    tool = query_tool.ruby_llm_tools.find { |t| t.name == "prjs" }

    assert_match "boom", tool.call(search: "x")[:error]
  end

  test "send_message stores the model answer" do
    with_chat_answer("Ecco i progetti") { Vectorsearch.new(@user.id).send_message("progetti?") }

    assert_equal "Ecco i progetti", Vectorsearch.new(@user.id).messages.last[:content]
  end

  test "an empty answer shows the error message instead of an empty bubble" do
    with_chat_answer("") { Vectorsearch.new(@user.id).send_message("progetti?") }

    assert_match "errore interno", Vectorsearch.new(@user.id).messages.last[:content]
  end
end
