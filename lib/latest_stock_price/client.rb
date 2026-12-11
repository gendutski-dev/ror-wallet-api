module LatestStockPrice
  class Client
    ENDPOINTS = {
      price:     { path: "/price",     param: "Identifier" },
      prices:    { path: "/prices",    param: "Identifiers" },
      price_all: { path: "/price_all", param: nil }
    }.freeze

    NETWORK_ERRORS = [
      SocketError, Timeout::Error, IOError, EOFError, OpenSSL::SSL::SSLError,
      Errno::ECONNREFUSED, Errno::ECONNRESET, Errno::EHOSTUNREACH
    ].freeze

    def initialize(configuration = LatestStockPrice.configuration)
      @config = configuration
    end

    def price(symbol)
      symbol = symbol.to_s.strip
      raise ArgumentError, "symbol must not be blank" if symbol.empty?

      get(:price, symbol)
    end

    def prices(symbols)
      list = Array(symbols).flat_map { |s| s.to_s.split(",") }.map(&:strip).reject(&:empty?)
      raise ArgumentError, "symbols must not be empty" if list.empty?

      get(:prices, list.join(","))
    end

    def price_all
      get(:price_all)
    end

    # The only point that touches the network; stubbed on test.
    # Returns an object that responds to #code and #body.
    def perform_request(path, params)
      uri                        = URI::HTTPS.build(
        host:  @config.host,
        path:  path,
        query: params.empty? ? nil : URI.encode_www_form(params)
      )
      request                    = Net::HTTP::Get.new(uri)
      request["X-RapidAPI-Key"]  = @config.api_key
      request["X-RapidAPI-Host"] = @config.host
      request["Accept"]          = "application/json"

      Net::HTTP.start(
        uri.host, uri.port,
        use_ssl:      true,
        open_timeout: @config.open_timeout,
        read_timeout: @config.read_timeout
      ) { |http| http.request(request) }
    end

    private

      def get(endpoint_key, value = nil)
        endpoint = ENDPOINTS.fetch(endpoint_key)
        params   = endpoint[:param] && value ? { endpoint[:param] => value } : {}
        request(endpoint[:path], params)
      end

      def request(path, params)
        if @config.api_key.to_s.strip.empty?
          raise AuthenticationError, "RapidAPI key is not configured (set RAPIDAPI_KEY)"
        end

        response =
          begin
            perform_request(path, params)
          rescue *NETWORK_ERRORS => e
            raise ConnectionError, "#{e.class}: #{e.message}"
          end

        handle_response(response)
      end

      def handle_response(response)
        status = response.code.to_i
        body   = response.body

        case status
          when 200..299
            parse_json(body, status)
          when 401, 403
            raise AuthenticationError.new("API rejected the credentials (HTTP #{status})", status: status, body: body)
          else
            raise ApiError.new("API returned HTTP #{status}", status: status, body: body)
        end
      end

      def parse_json(body, status)
        JSON.parse(body.to_s)
      rescue JSON::ParserError
        raise ApiError.new("API returned invalid JSON", status: status, body: body)
      end
  end
end
