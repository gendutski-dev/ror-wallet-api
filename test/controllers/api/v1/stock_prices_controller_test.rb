require "test_helper"

class Api::V1::StockPricesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user    = User.create!(name: "Tester", email: "api-test-stock@example.com", password: "password123")
    @headers = auth_headers_for(@user)
  end

  test "price calls the client with the uppercase symbol" do
    client = Minitest::Mock.new
    client.expect :price, { "symbol" => "AAPL", "lastPrice" => 190.1 }, [ "AAPL" ]

    LatestStockPrice::Client.stub :new, client do
      get "/api/v1/stock_prices/price", params: { symbol: "aapl" }, headers: @headers
    end

    assert_response :ok
    assert_equal "AAPL", json.dig("data", "symbol")
    client.verify
  end

  test "prices break down symbols separated by commas" do
    client = Minitest::Mock.new
    client.expect :prices, [], [ %w[AAPL MSFT] ]

    LatestStockPrice::Client.stub :new, client do
      get "/api/v1/stock_prices/prices", params: { symbols: "AAPL, msft" }, headers: @headers
    end

    assert_response :ok
    client.verify
  end

  test "price_all" do
    client = Minitest::Mock.new
    client.expect :price_all, []

    LatestStockPrice::Client.stub :new, client do
      get "/api/v1/stock_prices/price_all", headers: @headers
    end

    assert_response :ok
    client.verify
  end

  test "error from library -> 502" do
    failing              = Object.new
    def failing.price(*) = raise(LatestStockPrice::ApiError, "upstream down")

    LatestStockPrice::Client.stub :new, failing do
      get "/api/v1/stock_prices/price", params: { symbol: "AAPL" }, headers: @headers
    end

    assert_response :bad_gateway
    assert_equal "stock_price_unavailable", json.dig("error", "code")
  end

  test "without symbol -> 422" do
    get "/api/v1/stock_prices/price", headers: @headers

    assert_response :unprocessable_entity
  end

  test "without token -> 401" do
    get "/api/v1/stock_prices/price", params: { symbol: "AAPL" }

    assert_response :unauthorized
  end
end
