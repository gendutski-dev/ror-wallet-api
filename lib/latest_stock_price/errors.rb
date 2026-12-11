module LatestStockPrice
  class Error < StandardError
    attr_reader :status, :body

    def initialize(message = nil, status: nil, body: nil)
      super(message)
      @status = status
      @body   = body
    end
  end

  # Failed to connect: timeout, DNS, connection refused, TLS.
  class ConnectionError < Error; end

  # API responds non-2xx (other than 401/403) or body is not valid JSON.
  class ApiError < Error; end

  # Empty API key, or API rejected with 401/403.
  class AuthenticationError < Error; end
end
