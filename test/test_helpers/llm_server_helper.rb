require "socket"

# Local server standing in for the AI service, to test through the real RubyLLM stack
module LlmServerHelper
  LlmRequest = Struct.new(:path, :headers, :body)

  # Answers one request for each body given, in order, yielding the base URL.
  # Returns the requests received.
  def with_llm_server(*bodies)
    requests = []
    server = TCPServer.new("127.0.0.1", 0)
    thread = Thread.new do
      bodies.each do |body|
        client = server.accept
        requests << read_llm_request(client)
        json = body.to_json
        client.write "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: #{json.bytesize}\r\nConnection: close\r\n\r\n#{json}"
        client.close
      end
    end

    yield "http://127.0.0.1:#{server.addr[1]}/v1"
    requests
  ensure
    thread&.kill
    server&.close
  end

  private

  def read_llm_request(client)
    path = client.gets.split[1]
    headers = {}
    while (line = client.gets) && line != "\r\n"
      name, value = line.chomp.split(": ", 2)
      headers[name.downcase] = value
    end
    LlmRequest.new(path, headers, JSON.parse(client.read(headers["content-length"].to_i)))
  end
end
