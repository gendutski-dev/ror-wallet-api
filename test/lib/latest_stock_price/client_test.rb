require "test_helper"

class LatestStockPrice::ClientTest < ActiveSupport::TestCase
  FakeResponse = Struct.new(:code, :body)

  setup do
    config         = LatestStockPrice::Configuration.new
    config.api_key = "test-key"
    @client        = LatestStockPrice::Client.new(config)
  end

  # Stub perform_request; menangkap argumen yang dikirim ke jaringan.
  def with_response(code, body, calls = [])
    fake = ->(path, params) { calls << [ path, params ]; FakeResponse.new(code.to_s, body) }
    @client.stub(:perform_request, fake) { yield }
    calls
  end

  test "price sends symbol and returns parsed JSON" do
    calls = with_response(200, '{"symbol":"AAPL","lastPrice":190.1}') do
      result = @client.price("AAPL")
      assert_equal "AAPL", result["symbol"]
    end

    path, params = calls.first
    assert_equal "/price", path
    assert_equal({ "Identifier" => "AAPL" }, params)
  end

  test "prices combines an array of symbols with commas" do
    calls = with_response(200, "[]") { @client.prices(%w[AAPL MSFT]) }

    assert_equal "/prices", calls.first[0]
    assert_equal({ "Identifiers" => "AAPL,MSFT" }, calls.first[1])
  end

  test "prices accepts comma separated strings" do
    calls = with_response(200, "[]") { @client.prices("AAPL, MSFT") }

    assert_equal({ "Identifiers" => "AAPL,MSFT" }, calls.first[1])
  end

  test "price_all without parameter" do
    calls = with_response(200, "[]") { @client.price_all }

    assert_equal [ "/price_all", {} ], calls.first
  end

  test "empty symbol -> ArgumentError" do
    assert_raises(ArgumentError) { @client.price("  ") }
    assert_raises(ArgumentError) { @client.prices([]) }
  end

  test "empty API key -> AuthenticationError without calling the network" do
    config         = LatestStockPrice::Configuration.new
    config.api_key = ""
    client         = LatestStockPrice::Client.new(config)

    client.stub(:perform_request, ->(*) { flunk "may not call the network" }) do
      assert_raises(LatestStockPrice::AuthenticationError) { client.price_all }
    end
  end

  test "HTTP 401 dan 403 -> AuthenticationError" do
    [ 401, 403 ].each do |code|
      with_response(code, '{"message":"Invalid API key"}') do
        error = assert_raises(LatestStockPrice::AuthenticationError) { @client.price("AAPL") }
        assert_equal code, error.status
      end
    end
  end

  test "HTTP 500 -> ApiError carries status and body" do
    with_response(500, "boom") do
      error = assert_raises(LatestStockPrice::ApiError) { @client.price("AAPL") }
      assert_equal 500, error.status
      assert_equal "boom", error.body
    end
  end

  test "body is not JSON -> ApiError" do
    with_response(200, "<html>oops</html>") do
      assert_raises(LatestStockPrice::ApiError) { @client.price_all }
    end
  end

  test "timeout and network error -> ConnectionError" do
    [ Net::ReadTimeout, SocketError, Errno::ECONNREFUSED ].each do |klass|
      @client.stub(:perform_request, ->(*) { raise klass }) do
        assert_raises(LatestStockPrice::ConnectionError) { @client.price("AAPL") }
      end
    end
  end

  test "all derived library errors LatestStockPrice::Error" do
    [ LatestStockPrice::ConnectionError, LatestStockPrice::ApiError, LatestStockPrice::AuthenticationError ].each do |klass|
      assert_operator klass, :<, LatestStockPrice::Error
    end
  end
end
