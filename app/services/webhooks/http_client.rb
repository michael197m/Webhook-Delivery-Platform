require "json"
require "net/http"

module Webhooks
  class HttpClient
    Response = Data.define(:success?, :status_code, :body, :duration_ms, :error)

    NETWORK_ERRORS = [
      EOFError,
      IOError,
      SocketError,
      SystemCallError
    ].freeze

    def self.post_json(url:, body:, headers: {}, timeout_seconds: 5)
      new(
        url: url,
        body: body,
        headers: headers,
        timeout_seconds: timeout_seconds
      ).post_json
    end

    def initialize(url:, body:, headers:, timeout_seconds:)
      @uri = URI.parse(url)
      @body = body
      @headers = headers
      @timeout_seconds = timeout_seconds
    end

    def post_json
      started_at = monotonic_time
      response_from(perform_request, started_at)
    rescue Net::OpenTimeout, Net::ReadTimeout
      build_error_response(Errors::HTTP_TIMEOUT, started_at)
    rescue *NETWORK_ERRORS
      build_error_response(Errors::NETWORK_ERROR, started_at)
    end

    private

    attr_reader :uri, :body, :headers, :timeout_seconds

    def perform_request
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = timeout_seconds
      http.read_timeout = timeout_seconds
      http.request(request)
    end

    def request
      Net::HTTP::Post.new(uri.request_uri, request_headers).tap do |request|
        request.body = body.is_a?(String) ? body : JSON.generate(body)
      end
    end

    def request_headers
      { "Content-Type" => "application/json" }.merge(headers.transform_keys(&:to_s))
    end

    def response_from(response, started_at)
      build_response(
        success: response.is_a?(Net::HTTPSuccess),
        status_code: response.code.to_i,
        body: response.body,
        duration_ms: elapsed_ms(started_at)
      )
    end

    def build_error_response(error, started_at)
      build_response(
        success: false,
        status_code: nil,
        body: nil,
        duration_ms: elapsed_ms(started_at),
        error: error
      )
    end

    def build_response(success:, status_code:, body:, duration_ms:, error: nil)
      Response.new(
        success?: success,
        status_code: status_code,
        body: body,
        duration_ms: duration_ms,
        error: error
      )
    end

    def elapsed_ms(started_at)
      ((monotonic_time - started_at) * 1000).round
    end

    def monotonic_time
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
