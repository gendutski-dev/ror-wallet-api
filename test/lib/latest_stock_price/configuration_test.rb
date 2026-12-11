require "test_helper"

class LatestStockPrice::ConfigurationTest < ActiveSupport::TestCase
  teardown { LatestStockPrice.reset_configuration! }

  test "default host dan timeout" do
    config = LatestStockPrice::Configuration.new

    assert_equal "latest-stock-price.p.rapidapi.com", config.host
    assert_equal 5, config.open_timeout
    assert_equal 10, config.read_timeout
  end

  test "configure changes the global configuration" do
    LatestStockPrice.configure { |c| c.api_key = "abc"; c.host = "example.test" }

    assert_equal "abc", LatestStockPrice.configuration.api_key
    assert_equal "example.test", LatestStockPrice.configuration.host
  end

  test "VERSION defined" do
    assert_match(/\A\d+\.\d+\.\d+\z/, LatestStockPrice::VERSION)
  end
end
