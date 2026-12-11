require "test_helper"
require "support/auth_test_helper"

class Api::V1::SessionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(name: "Tester", email: "api-test-login@example.com", password: "password123")
  end

  test "login successfully returns token and only saves digest" do
    post "/api/v1/sessions", params: { email: "API-Test-Login@example.com", password: "password123" }, as: :json

    assert_response :created
    token = json.dig("data", "token")
    assert token.present?
    assert_nil Session.find_by(token_digest: token)
    assert Session.exists?(token_digest: Session.digest(token), user_id: @user.id)
  end

  test "login failed with wrong password" do
    post "/api/v1/sessions", params: { email: @user.email, password: "salah" }, as: :json

    assert_response :unauthorized
    assert_equal "invalid_credentials", json.dig("error", "code")
  end

  test "protected endpoint rejects requests without token" do
    get "/api/v1/wallets/#{@user.wallet.id}"

    assert_response :unauthorized
    assert_equal "unauthorized", json.dig("error", "code")
  end

  test "expired token rejected" do
    session, token = Session.issue_for(@user)
    session.update!(expires_at: 1.minute.ago)

    get "/api/v1/wallets/#{@user.wallet.id}", headers: { "Authorization" => "Bearer #{token}" }

    assert_response :unauthorized
  end

  test "authenticated request updates last_used_at" do
    session, token = Session.issue_for(@user)
    session.update_columns(last_used_at: 2.hours.ago)

    get "/api/v1/wallets/#{@user.wallet.id}", headers: { "Authorization" => "Bearer #{token}" }

    assert_response :ok
    assert session.reload.last_used_at > 1.minute.ago
  end

  test "logout deletes the current session" do
    session, token = Session.issue_for(@user)
    headers        = { "Authorization" => "Bearer #{token}" }

    delete "/api/v1/sessions", headers: headers
    assert_response :ok
    assert_not Session.exists?(session.id)

    get "/api/v1/wallets/#{@user.wallet.id}", headers: headers
    assert_response :unauthorized
  end
end
