module LatestStockPrice
  class Configuration
    DEFAULT_HOST = "latest-stock-price.p.rapidapi.com".freeze

    attr_accessor :api_key, :host, :open_timeout, :read_timeout

    def initialize
      @api_key      = ENV["RAPIDAPI_KEY"]
      @host         = DEFAULT_HOST
      @open_timeout = 5
      @read_timeout = 10
    end
  end
end
