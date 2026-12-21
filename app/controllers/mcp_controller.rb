# frozen_string_literal: true

require "uri"

# Streamable HTTP endpoint (/mcp) for the Matilda Model Context Protocol server.
# Stateless and cookie-free (ActionController::API): authenticates exclusively
# via Authorization: Bearer <api_key> or X-API-Key: <api_key> and validates Origin
# against DNS rebinding / cross-origin browser requests.
class McpController < ActionController::API
  UNAUTHORIZED_CODE = -32_001
  FORBIDDEN_ORIGIN_CODE = -32_003

  before_action :validate_origin!
  before_action :authenticate_mcp_user!

  # POST /mcp
  def create
    payload = parse_json_body
    return unless payload
    return unless valid_protocol_version?(payload)

    result = Mcp::Server.new(@current_user, propose_writes: false).handle(payload)
    response.set_header("MCP-Protocol-Version", Mcp::Server::LATEST_VERSION)

    result.nil? ? head(:accepted) : render(json: result, status: :ok)
  end

  # GET /mcp — stateless server without unsolicited SSE push stream (MCP spec: 405)
  def show
    response.set_header("Allow", "POST, DELETE")
    head :method_not_allowed
  end

  # DELETE /mcp — acknowledges client session termination
  def destroy
    head :no_content
  end

  private

  def parse_json_body
    raw = request.raw_post
    raise JSON::ParserError if raw.blank?

    JSON.parse(raw)
  rescue JSON::ParserError
    render json: {
      jsonrpc: "2.0",
      id: nil,
      error: { code: Mcp::Server::PARSE_ERROR, message: "Parse error" }
    }, status: :bad_request
    nil
  end

  def valid_protocol_version?(payload)
    version = request.headers["MCP-Protocol-Version"].presence
    return true unless version
    return true if payload.is_a?(Hash) && %w[initialize server/discover].include?(payload["method"])
    return true if Mcp::Server::SUPPORTED_VERSIONS.include?(version)

    render json: {
      jsonrpc: "2.0",
      id: payload.is_a?(Hash) ? payload["id"] : nil,
      error: { code: Mcp::Server::INVALID_REQUEST, message: "Unsupported MCP-Protocol-Version: #{version}" }
    }, status: :bad_request
    false
  end

  def validate_origin!
    origin = request.headers["Origin"]
    return true if origin.nil?
    return true if allowed_origin?(origin.to_s)

    render json: {
      jsonrpc: "2.0",
      id: nil,
      error: { code: FORBIDDEN_ORIGIN_CODE, message: "Origin non consentita" }
    }, status: :forbidden
    false
  end

  def allowed_origin?(origin)
    uri = URI.parse(origin)
    return false unless (uri.is_a?(URI::HTTP) || uri.is_a?(URI::HTTPS)) && uri.host.present?
    return true if uri.scheme == request.scheme && uri.host == request.host && uri.port == request.port

    allowed = ENV["MCP_ALLOWED_ORIGINS"].to_s.split(",").map(&:strip).reject(&:empty?)
    allowed.include?(origin)
  rescue URI::InvalidURIError
    false
  end

  def authenticate_mcp_user!
    auth = Mcp::Auth.authenticate(request.headers)
    if auth.authenticated?
      @current_user = auth.user
      return true
    end

    response.set_header("WWW-Authenticate", auth.www_authenticate)
    render json: {
      jsonrpc: "2.0",
      id: nil,
      error: { code: UNAUTHORIZED_CODE, message: auth.message }
    }, status: :unauthorized
    false
  end
end
