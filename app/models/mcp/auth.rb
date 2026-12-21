# frozen_string_literal: true

# Authenticates MCP requests with a personal user API key passed via either
# Authorization: Bearer <key> (standard MCP / RFC 6750) or X-API-Key: <key>.
# Cookies and query parameters are never accepted, and dual mismatched headers
# are rejected to prevent credential smuggling.
module Mcp
  class Auth
    REALM = "Matilda MCP"
    MAX_TOKEN_BYTES = 256
    BEARER_PATTERN = /\ABearer\s+(\S+)\z/i
    KEY_PATTERN = /\A\S+\z/

    Result = Data.define(:user, :error) do
      def authenticated?
        !user.nil?
      end

      def www_authenticate
        return %(Bearer realm="#{REALM}") if error == :missing_token

        %(Bearer realm="#{REALM}", error="invalid_token")
      end

      def message
        error == :missing_token ? "API key non fornita" : "API key non valida"
      end
    end

    def self.authenticate(headers)
      new(headers).authenticate
    end

    def initialize(headers)
      @headers = headers
    end

    def authenticate
      token, error = extract_token
      return Result.new(user: nil, error: error) if error
      return Result.new(user: nil, error: :invalid_token) if token.bytesize > MAX_TOKEN_BYTES

      user = User.find_by(api_key: token)
      # Constant-time check guards against case-insensitive DB collations too
      unless user&.api_key.present? && ActiveSupport::SecurityUtils.secure_compare(user.api_key, token)
        return Result.new(user: nil, error: :invalid_token)
      end

      Result.new(user: user, error: nil)
    end

    private

    def extract_token
      raw_auth = header_value("Authorization")
      raw_api_key = header_value("X-API-Key")
      return [ nil, :missing_token ] if raw_auth.nil? && raw_api_key.nil?

      bearer_token = nil
      if !raw_auth.nil?
        match = BEARER_PATTERN.match(raw_auth.to_s.strip)
        return [ nil, :invalid_token ] unless match

        bearer_token = match[1]
      end

      api_key_token = nil
      if !raw_api_key.nil?
        stripped = raw_api_key.to_s.strip
        return [ nil, :invalid_token ] unless KEY_PATTERN.match?(stripped)

        api_key_token = stripped
      end

      if bearer_token && api_key_token && !ActiveSupport::SecurityUtils.secure_compare(bearer_token, api_key_token)
        return [ nil, :invalid_token ]
      end

      [ bearer_token || api_key_token, nil ]
    end

    def header_value(name)
      if @headers.is_a?(Hash)
        _, value = @headers.find { |k, _| k.to_s.casecmp?(name) }
        value
      else
        @headers[name]
      end
    end
  end
end
