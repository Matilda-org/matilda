# frozen_string_literal: true

require "test_helper"

class McpControllerTest < ActionDispatch::IntegrationTest
  setup do
    Rails.cache.clear
    @user = users(:one)
  end

  def bearer_headers(token = @user.api_key, extra = {})
    { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }.merge(extra)
  end

  def mcp_post(payload, headers: bearer_headers)
    raw = payload.is_a?(String) ? payload : JSON.generate(payload)
    post "/mcp", params: raw, headers: headers
  end

  def json_body
    JSON.parse(@response.body)
  end

  # Authentication criteria
  ##

  test "rejects unauthenticated POST, GET and DELETE with WWW-Authenticate Bearer header" do
    post "/mcp", params: JSON.generate({ jsonrpc: "2.0", id: 1, method: "ping" }), headers: { "Content-Type" => "application/json" }
    assert_response :unauthorized
    assert_equal 'Bearer realm="Matilda MCP"', @response.headers["WWW-Authenticate"]
    assert_equal(-32_001, json_body.dig("error", "code"))

    get "/mcp"
    assert_response :unauthorized
    assert_equal 'Bearer realm="Matilda MCP"', @response.headers["WWW-Authenticate"]

    delete "/mcp"
    assert_response :unauthorized
  end

  test "rejects API key passed in query string or web session cookie without auth header" do
    sign_in_as(@user)

    post "/mcp?api_key=#{@user.api_key}",
      params: JSON.generate({ jsonrpc: "2.0", id: 1, method: "ping" }),
      headers: { "Content-Type" => "application/json" }
    assert_response :unauthorized
  end

  test "rejects invalid tokens, non-Bearer schemes, oversized tokens and mismatched dual headers" do
    [
      { "Authorization" => "Bearer wrong_key" },
      { "Authorization" => "Basic #{Base64.strict_encode64(@user.api_key)}" },
      { "Authorization" => "Bearer" },
      { "X-API-Key" => "   " },
      { "Authorization" => "Bearer #{'a' * 300}" },
      { "Authorization" => "Bearer #{@user.api_key}", "X-API-Key" => users(:two).api_key }
    ].each do |bad_auth|
      mcp_post({ jsonrpc: "2.0", id: 1, method: "ping" }, headers: bad_auth.merge("Content-Type" => "application/json"))
      assert_response :unauthorized
      assert_includes @response.headers["WWW-Authenticate"], 'error="invalid_token"'
    end
  end

  test "accepts Bearer token, X-API-Key header and matching dual headers, and revokes old key on regeneration" do
    mcp_post({ jsonrpc: "2.0", id: 1, method: "ping" }, headers: bearer_headers)
    assert_response :ok
    assert_equal({}, json_body["result"])

    mcp_post({ jsonrpc: "2.0", id: 2, method: "ping" }, headers: { "X-API-Key" => @user.api_key, "Content-Type" => "application/json" })
    assert_response :ok

    mcp_post({ jsonrpc: "2.0", id: 3, method: "ping" }, headers: bearer_headers(@user.api_key, "X-API-Key" => @user.api_key))
    assert_response :ok

    old_key = @user.api_key
    @user.regenerate_api_key

    mcp_post({ jsonrpc: "2.0", id: 4, method: "ping" }, headers: bearer_headers(old_key))
    assert_response :unauthorized

    mcp_post({ jsonrpc: "2.0", id: 5, method: "ping" }, headers: bearer_headers(@user.reload.api_key))
    assert_response :ok
  end

  # Origin / DNS rebinding guard
  ##

  test "validates Origin header when present" do
    mcp_post({ jsonrpc: "2.0", id: 1, method: "ping" }, headers: bearer_headers(@user.api_key, "Origin" => "https://evil.example"))
    assert_response :forbidden

    mcp_post({ jsonrpc: "2.0", id: 1, method: "ping" }, headers: bearer_headers(@user.api_key, "Origin" => "null"))
    assert_response :forbidden

    mcp_post({ jsonrpc: "2.0", id: 1, method: "ping" }, headers: bearer_headers(@user.api_key, "Origin" => "http://www.example.com"))
    assert_response :ok
  end

  # Streamable HTTP & JSON-RPC protocol
  ##

  test "handles GET with 405, DELETE with 204, notifications with 202 and invalid JSON or protocol version with 400" do
    get "/mcp", headers: { "Authorization" => "Bearer #{@user.api_key}" }
    assert_response :method_not_allowed
    assert_equal "POST, DELETE", @response.headers["Allow"]

    delete "/mcp", headers: { "Authorization" => "Bearer #{@user.api_key}" }
    assert_response :no_content

    mcp_post({ jsonrpc: "2.0", method: "notifications/initialized" })
    assert_response :accepted
    assert_empty @response.body

    mcp_post("{invalid json")
    assert_response :bad_request
    assert_equal(-32_700, json_body.dig("error", "code"))

    mcp_post({ jsonrpc: "2.0", id: 1, method: "ping" }, headers: bearer_headers(@user.api_key, "MCP-Protocol-Version" => "1999-01-01"))
    assert_response :bad_request
    assert_equal(-32_600, json_body.dig("error", "code"))
  end

  test "initialize negotiates protocol version and exposes user context and tools with direct descriptions and annotations" do
    mcp_post({
      jsonrpc: "2.0",
      id: "init-1",
      method: "initialize",
      params: { protocolVersion: "2025-11-25", capabilities: {}, clientInfo: { name: "test", version: "1.0" } }
    })
    assert_response :ok
    result = json_body["result"]
    assert_equal "2025-11-25", result["protocolVersion"]
    assert_equal "matilda", result.dig("serverInfo", "name")
    assert_includes result["instructions"], @user.complete_name
    assert_includes result["instructions"], "user_id: #{@user.id}"

    mcp_post({ jsonrpc: "2.0", id: "list-1", method: "tools/list" })
    assert_response :ok
    tools = json_body.dig("result", "tools")

    prjs = tools.find { |t| t["name"] == "prjs" }
    assert_equal true, prjs.dig("annotations", "readOnlyHint")
    assert_equal false, prjs.dig("annotations", "destructiveHint")

    tasks_create = tools.find { |t| t["name"] == "tasks_create" }
    assert_equal false, tasks_create.dig("annotations", "readOnlyHint")
    assert_equal false, tasks_create.dig("annotations", "destructiveHint")
    assert_not_includes tasks_create["description"], "Propose"

    crm_send = tools.find { |t| t["name"] == "crm_communication_send" }
    assert_equal true, crm_send.dig("annotations", "destructiveHint")
  end

  test "external tools/call enforces policies, membership scoping, argument validation and executes writes directly" do
    member_project = Project.create!(code: "MEM", name: "Visible Project", year: 2026)
    Project.create!(code: "HID", name: "Hidden Project", year: 2026)

    restricted = users(:two)
    member_project.projects_members.create!(user: restricted, role: "member")
    restricted.update_policies([ "only_data_projects_as_member" ])

    # Scoped read
    mcp_post(
      { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: "prjs", arguments: {} } },
      headers: bearer_headers(restricted.api_key)
    )
    assert_response :ok
    text = json_body.dig("result", "content", 0, "text")
    assert_includes text, "Visible Project"
    assert_not_includes text, "Hidden Project"

    # Denied write without tasks_create policy
    assert_no_difference "Task.count" do
      mcp_post(
        { jsonrpc: "2.0", id: 2, method: "tools/call", params: { name: "tasks_create", arguments: { user_id: restricted.id, title: "Nope" } } },
        headers: bearer_headers(restricted.api_key)
      )
    end
    assert_response :ok
    assert_equal true, json_body.dig("result", "isError")
    assert_match "Non hai i permessi", json_body.dig("result", "content", 0, "text")

    # Direct write once tasks_create policy is granted (no web proposal step needed)
    restricted.update_policies([ "only_data_projects_as_member", "tasks_create" ])
    assert_difference "Task.count", 1 do
      mcp_post(
        { jsonrpc: "2.0", id: 3, method: "tools/call", params: { name: "tasks_create", arguments: { user_id: restricted.id, title: "Created via MCP" } } },
        headers: bearer_headers(restricted.api_key)
      )
    end
    assert_response :ok
    assert_nil json_body.dig("result", "isError")
    assert_match "Task «Created via MCP» creato", json_body.dig("result", "content", 0, "text")

    # Argument validation & unknown tool
    mcp_post({ jsonrpc: "2.0", id: 4, method: "tools/call", params: { name: "tasks_create", arguments: { title: "Missing user_id" } } })
    assert_equal true, json_body.dig("result", "isError")
    assert_match "Missing required argument: user_id", json_body.dig("result", "content", 0, "text")

    mcp_post({ jsonrpc: "2.0", id: 5, method: "tools/call", params: { name: "prjs", arguments: { archived: "not_bool" } } })
    assert_equal true, json_body.dig("result", "isError")
    assert_match "Invalid argument 'archived'", json_body.dig("result", "content", 0, "text")

    mcp_post({ jsonrpc: "2.0", id: 6, method: "tools/call", params: { name: "nonexistent_tool", arguments: {} } })
    assert_equal(-32_602, json_body.dig("error", "code"))
  end
end
