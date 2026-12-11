require "test_helper"

class Api::V1::WalletsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @alice   = User.create!(name: "Alice", email: "api-test-alice@example.com", password: "password123")
    @wallet  = @alice.wallet
    @headers = auth_headers_for(@alice)
  end

  test "show returns wallet details and balance as a decimal string" do
    CreditTransaction.create!(target_wallet: @wallet, amount: 150_000)

    get "/api/v1/wallets/#{@wallet.id}", headers: @headers

    assert_response :ok
    assert_equal "150000.00", json.dig("data", "balance")
    assert_equal "User", json.dig("data", "owner_type")
  end

  test "show wallet does not exist -> 404" do
    get "/api/v1/wallets/0", headers: @headers

    assert_response :not_found
    assert_equal "not_found", json.dig("error", "code")
  end

  test "new deposit -> 201, same reference and same parameters -> 200 without new transaction" do
    params = { amount: "100.00", description: "topup", reference: "dep-1" }

    assert_difference -> { Transaction.count }, 1 do
      post "/api/v1/wallets/#{@wallet.id}/deposit", params: params, headers: @headers, as: :json
    end
    assert_response :created

    assert_no_difference -> { Transaction.count } do
      post "/api/v1/wallets/#{@wallet.id}/deposit", params: params, headers: @headers, as: :json
    end
    assert_response :ok
  end

  test "same reference with different parameters -> 409" do
    post "/api/v1/wallets/#{@wallet.id}/deposit", params: { amount: "100.00", reference: "dep-2" }, headers: @headers, as: :json
    post "/api/v1/wallets/#{@wallet.id}/deposit", params: { amount: "200.00", reference: "dep-2" }, headers: @headers, as: :json

    assert_response :conflict
    assert_equal "reference_conflict", json.dig("error", "code")
  end

  test "deposit with invalid amount -> 422" do
    post "/api/v1/wallets/#{@wallet.id}/deposit", params: { amount: "-5" }, headers: @headers, as: :json

    assert_response :unprocessable_entity
  end

  test "withdrawal successful and balance reduced" do
    CreditTransaction.create!(target_wallet: @wallet, amount: 500)

    post "/api/v1/wallets/#{@wallet.id}/withdraw", params: { amount: "200.50" }, headers: @headers, as: :json

    assert_response :created
    assert_equal BigDecimal("299.50"), @wallet.reload.balance
  end

  test "withdraw exceeding balance -> 422 insufficient_balance" do
    CreditTransaction.create!(target_wallet: @wallet, amount: 50)

    post "/api/v1/wallets/#{@wallet.id}/withdraw", params: { amount: "100" }, headers: @headers, as: :json

    assert_response :unprocessable_entity
    assert_equal "insufficient_balance", json.dig("error", "code")
  end

  test "transactions: pagination and meta" do
    3.times { |i| CreditTransaction.create!(target_wallet: @wallet, amount: 10 + i) }

    get "/api/v1/wallets/#{@wallet.id}/transactions", params: { page: 2, per_page: 2 }, headers: @headers

    assert_response :ok
    assert_equal 1, json["data"].size
    assert_equal({ "page" => 2, "per_page" => 2, "total" => 3 }, json["meta"])
  end

  test "transactions: per_page is limited to a maximum of 100" do
    get "/api/v1/wallets/#{@wallet.id}/transactions", params: { per_page: 1000 }, headers: @headers

    assert_equal 100, json.dig("meta", "per_page")
  end
end
