# frozen_string_literal: true

# JSON-RPC 2.0 Model Context Protocol server bound to an authenticated User.
# Enforces all row-level (only_data_projects_as_member) and feature-level
# (Users::Policy) checks through QueryDatabaseTool and ActionsTool.
#
# External MCP requests run with propose_writes: false (direct execution after
# policy/validation checks, with readOnly/destructive tool annotations).
# Portal chat runs with propose_writes: true so write actions create confirmation
# proposals against prompt injection from fetched web pages.
module Mcp
  class Server
    SERVER_NAME = "matilda"
    SERVER_VERSION = "1.0.0"
    SUPPORTED_VERSIONS = %w[2025-11-25 2025-06-18 2025-03-26 2024-11-05].freeze
    LATEST_VERSION = SUPPORTED_VERSIONS.first

    PARSE_ERROR = -32_700
    INVALID_REQUEST = -32_600
    METHOD_NOT_FOUND = -32_601
    INVALID_PARAMS = -32_602
    INTERNAL_ERROR = -32_603

    def initialize(user, propose_writes: false)
      raise ArgumentError, "Authenticated user required" unless user.is_a?(User)

      @user = user
      @propose_writes = propose_writes
      @query_tool = VectorsearchTools::QueryDatabaseTool.new(@user)
      @actions_tool = VectorsearchTools::ActionsTool.new(@user, propose: @propose_writes)
    end

    def proposals
      @actions_tool.proposals
    end

    # Processes a parsed JSON-RPC 2.0 message (Hash) or batch (Array).
    # Returns nil when the input contains only notifications/responses (HTTP 202).
    def handle(payload)
      if payload.is_a?(Array)
        return error_response(nil, INVALID_REQUEST, "Invalid Request") if payload.empty?

        responses = payload.filter_map { |item| handle_single(item) }
        responses.empty? ? nil : responses
      elsif payload.is_a?(Hash)
        handle_single(payload)
      else
        error_response(nil, INVALID_REQUEST, "Invalid Request")
      end
    end

    private

    def handle_single(message)
      return error_response(nil, INVALID_REQUEST, "Invalid Request") unless message.is_a?(Hash)
      return error_response(message["id"], INVALID_REQUEST, "Invalid Request") unless message["jsonrpc"] == "2.0"

      # Client responses to server messages carry result/error without method
      if !message.key?("method")
        return nil if message.key?("id") && (message.key?("result") || message.key?("error"))

        return error_response(message["id"], INVALID_REQUEST, "Invalid Request")
      end

      method = message["method"]
      return error_response(message["id"], INVALID_REQUEST, "Invalid Request") unless method.is_a?(String)

      # JSON-RPC notifications have no id and expect no response
      return nil unless message.key?("id")

      id = message["id"]
      params = message["params"]
      return error_response(id, INVALID_PARAMS, "Invalid params") unless params.nil? || params.is_a?(Hash)

      dispatch(id, method, params || {})
    rescue StandardError => e
      Rails.logger.error("Mcp::Server error: #{e.class}: #{e.message}")
      error_response(message.is_a?(Hash) ? message["id"] : nil, INTERNAL_ERROR, "Internal error")
    end

    def dispatch(id, method, params)
      case method
      when "initialize"
        requested = params["protocolVersion"].to_s
        negotiated = SUPPORTED_VERSIONS.include?(requested) ? requested : LATEST_VERSION
        result_response(id, {
          "protocolVersion" => negotiated,
          "capabilities" => { "tools" => {} },
          "serverInfo" => { "name" => SERVER_NAME, "version" => SERVER_VERSION },
          "instructions" => server_instructions
        })
      when "ping"
        result_response(id, {})
      when "tools/list"
        result_response(id, { "tools" => tools_list })
      when "tools/call"
        call_tool(id, params)
      when "resources/list"
        result_response(id, { "resources" => [] })
      when "resources/templates/list"
        result_response(id, { "resourceTemplates" => [] })
      when "prompts/list"
        result_response(id, { "prompts" => [] })
      else
        error_response(id, METHOD_NOT_FOUND, "Method not found: #{method}")
      end
    end

    def tools_list
      direct = !@propose_writes
      @query_tool.mcp_tools(direct_descriptions: direct) + @actions_tool.mcp_tools(direct_descriptions: direct)
    end

    def call_tool(id, params)
      name = params["name"]
      return error_response(id, INVALID_PARAMS, "Missing tool name") unless name.is_a?(String) && name.present?

      raw_args = params.fetch("arguments", {})
      raw_args = {} if raw_args.nil?
      return error_response(id, INVALID_PARAMS, "Tool arguments must be an object") unless raw_args.is_a?(Hash)

      tool_sym = name.to_sym
      owner, definition = resolve_tool(tool_sym)
      return error_response(id, INVALID_PARAMS, "Unknown tool: #{name}") unless owner

      arguments, validation_error = validate_arguments(definition[:schema], raw_args)
      return tool_result_response(id, validation_error, is_error: true) if validation_error

      text, is_error = invoke_tool(owner, tool_sym, arguments)
      tool_result_response(id, text, is_error: is_error)
    end

    def resolve_tool(tool_sym)
      if (definition = @query_tool.class.functions[tool_sym])
        [ @query_tool, definition ]
      elsif (definition = @actions_tool.class.functions[tool_sym])
        [ @actions_tool, definition ]
      end
    end

    def validate_arguments(schema, raw_args)
      properties = schema[:properties]
      schema[:required].each do |required_key|
        if !raw_args.key?(required_key) || raw_args[required_key].nil?
          return [ nil, "Missing required argument: #{required_key}" ]
        end
      end

      clean = {}
      properties.each do |prop_sym, prop_schema|
        key = prop_sym.to_s
        next unless raw_args.key?(key) && !raw_args[key].nil?

        value = raw_args[key]
        type_error = check_type(key, value, prop_schema)
        return [ nil, type_error ] if type_error

        clean[prop_sym] = value
      end

      [ clean, nil ]
    end

    def check_type(key, value, prop_schema)
      valid_type = case prop_schema[:type]
      when "string" then value.is_a?(String)
      when "integer" then value.is_a?(Integer)
      when "boolean" then value == true || value == false
      else true
      end
      return "Invalid argument '#{key}': expected #{prop_schema[:type]}" unless valid_type

      if prop_schema[:enum] && !prop_schema[:enum].include?(value)
        return "Invalid argument '#{key}': must be one of #{prop_schema[:enum].join(', ')}"
      end

      nil
    end

    def invoke_tool(owner, tool_sym, arguments)
      if owner.equal?(@actions_tool)
        @actions_tool.mcp_call(tool_sym, arguments)
      else
        [ owner.public_send(tool_sym, arguments).to_s, false ]
      end
    rescue StandardError => e
      Rails.logger.error("Mcp::Server tool #{tool_sym}: #{e.class}: #{e.message}")
      [ "The #{tool_sym} tool failed: #{e.message}", true ]
    end

    def server_instructions
      [
        "Matilda project management (projects, boards, tasks, time tracking, credentials) and CRM (contacts, campaigns, communications) MCP server.",
        "Authenticated user: #{@user.complete_name} (user_id: #{@user.id}).",
        "Today is #{Date.today.iso8601}."
      ].join(" ")
    end

    def tool_result_response(id, text, is_error: false)
      result = { "content" => [ { "type" => "text", "text" => text.to_s } ] }
      result["isError"] = true if is_error
      result_response(id, result)
    end

    def result_response(id, result)
      { "jsonrpc" => "2.0", "id" => id, "result" => result }
    end

    def error_response(id, code, message)
      { "jsonrpc" => "2.0", "id" => id, "error" => { "code" => code, "message" => message } }
    end
  end
end
