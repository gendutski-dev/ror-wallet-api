require "test_helper"

class Api::V1::TransfersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @alice   = User.create!(name: "Alice", email: "api-test-t-alice@example.com", password: "password123")
    @team    = Team.create!(name: "Api Test Team")
    CreditTransaction.create!(target_wallet: @alice.wallet, amount: 1000)
    @headers = auth_headers_for(@alice)
  end

  test "transfer successfully moved balance between wallets" do
    post "/api/v1/transfers",
      params: { source_wallet_id: @alice.wallet.id, target_wallet_id: @team.wallet.id, amount: "250.00", reference: "tr-1" },
      headers: @headers, as: :json

    assert_response :created
    assert_equal BigDecimal("750"), @alice.wallet.reload.balance
    assert_equal BigDecimal("250"), @team.wallet.reload.balance
  end

  test "idempotent transfer with the same reference -> 200" do
    params = { source_wallet_id: @alice.wallet.id, target_wallet_id: @team.wallet.id, amount: "100", reference: "tr-2" }
    post "/api/v1/transfers", params: params, headers: @headers, as: :json
    post "/api/v1/transfers", params: params, headers: @headers, as: :json

    assert_response :ok
    assert_equal BigDecimal("900"), @alice.wallet.reload.balance
  end

  test "transfer balance less -> 422 and no change in balance" do
    post "/api/v1/transfers",
      params: { source_wallet_id: @alice.wallet.id, target_wallet_id: @team.wallet.id, amount: "5000" },
      headers: @headers, as: :json

    assert_response :unprocessable_entity
    assert_equal BigDecimal("1000"), @alice.wallet.reload.balance
    assert_equal BigDecimal("0"), @team.wallet.reload.balance
  end

  test "transfer ke wallet sendiri -> 422" do
    post "/api/v1/transfers",
      params: { source_wallet_id: @alice.wallet.id, target_wallet_id: @alice.wallet.id, amount: "10" },
      headers: @headers, as: :json

    assert_response :unprocessable_entity
  end

  test "transfer with wallet does not exist -> 404" do
    post "/api/v1/transfers",
      params: { source_wallet_id: @alice.wallet.id, target_wallet_id: 0, amount: "10" },
      headers: @headers, as: :json

    assert_response :not_found
  end

  test "transfer without source_wallet_id -> 422" do
    post "/api/v1/transfers", params: { target_wallet_id: @team.wallet.id, amount: "10" }, headers: @headers, as: :json

    assert_response :unprocessable_entity
  end
end
