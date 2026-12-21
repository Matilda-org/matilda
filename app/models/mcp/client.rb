# frozen_string_literal: true

# RubyLLM::MCP client used by Matilda's AI assistant to access the Matilda MCP
# server as the current user. Connects in-process via Mcp::Transport (same Bearer
# auth and JSON-RPC protocol as external clients) or remotely via ::remote.
module Mcp
  class Client < RubyLLM::MCP
    self.default_name = "matilda"

    inputs :user, :propose_writes
    transport :in_process_transport

    def self.remote(url:, api_key:)
      RubyLLM.mcp(name: "matilda", url: url, bearer_token: api_key)
    end

    def proposals
      @in_process_transport&.proposals || []
    end

    private

    def in_process_transport
      user.regenerate_api_key if user.api_key.blank?
      propose = propose_writes.nil? ? true : propose_writes
      @in_process_transport ||= Mcp::Transport.new(api_key: user.api_key, propose_writes: propose)
    end
  end
end
