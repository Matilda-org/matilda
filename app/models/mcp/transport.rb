# frozen_string_literal: true

# In-process RubyLLM::MCP transport that speaks JSON-RPC directly to Mcp::Server,
# authenticating each session with the user's Bearer API key through Mcp::Auth
# just like an HTTP request, without requiring a loopback TCP socket.
module Mcp
  class Transport
    def initialize(api_key:, propose_writes: true)
      @api_key = api_key
      @propose_writes = propose_writes
      @proposals = []
    end

    attr_reader :proposals

    def request(message, version:, timeout: nil, headers: {})
      wire_message = JSON.parse(JSON.generate(message))
      response = current_server.handle(wire_message)
      @proposals = current_server.proposals
      JSON.parse(JSON.generate(response))
    end

    def notify(message, version:)
      wire_message = JSON.parse(JSON.generate(message))
      current_server.handle(wire_message)
      nil
    end

    def cancel(notification, version:)
      notify(notification, version: version)
    end

    def close
      @proposals = @server.proposals if @server
      @server = nil
    end

    private

    def current_server
      @server ||= begin
        auth = Mcp::Auth.authenticate({ "Authorization" => "Bearer #{@api_key}" })
        raise RubyLLM::UnauthorizedError, auth.message unless auth.authenticated?

        Mcp::Server.new(auth.user, propose_writes: @propose_writes)
      end
    end
  end
end
