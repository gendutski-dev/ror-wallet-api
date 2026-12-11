module Api
  module V1
    class StockPricesController < ApplicationController
      rescue_from LatestStockPrice::Error do |e|
        render_error(:bad_gateway, "stock_price_unavailable", "Failed to fetch stock price: #{e.message}")
      end

      def price
        render_data(client.price(params.require(:symbol).to_s.strip.upcase))
      end

      def prices
        symbols = params.require(:symbols).to_s.split(",").map { |s| s.strip.upcase }.reject(&:blank?)
        raise ActionController::ParameterMissing, :symbols if symbols.empty?

        render_data(client.prices(symbols))
      end

      def price_all
        render_data(client.price_all)
      end

      private

        def client
          LatestStockPrice::Client.new
        end
    end
  end
end
