require "net/http"
require "openssl"
require "json"
require "uri"

require_relative "latest_stock_price/version"
require_relative "latest_stock_price/errors"
require_relative "latest_stock_price/configuration"
require_relative "latest_stock_price/client"

# Client for the "Latest Stock Price" API (RapidAPI).
#
#   LatestStockPrice.configure { |c| c.api_key = ENV["RAPIDAPI_KEY"] }
#   client = LatestStockPrice::Client.new
#   client.price("AAPL")
#   client.prices(%w[AAPL MSFT])
#   client.price_all
module LatestStockPrice
  class << self
    def configuration
      @configuration ||= Configuration.new
    end

    def configure
      yield(configuration)
    end

    def reset_configuration!
      @configuration = nil
    end
  end
end
