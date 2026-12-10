require "test_helper"

class WalletTest < ActiveSupport::TestCase
  test "balance is zero without transactions" do
    assert_equal 0, wallets(:user_wallet).balance
  end

  test "balance is incoming minus outgoing" do
    CreditTransaction.create!(target_wallet: wallets(:user_wallet), amount: 100)
    DebitTransaction.create!(source_wallet: wallets(:user_wallet), amount: 30)
    TransferTransaction.create!(
      source_wallet: wallets(:user_wallet),
      target_wallet: wallets(:second_user_wallet),
      amount:        20
    )

    assert_equal 50, wallets(:user_wallet).balance
    assert_equal 20, wallets(:second_user_wallet).balance
  end

  test "each owner can only have one wallet" do
    duplicate = Wallet.new(owner: users(:user_one))
    assert_not duplicate.valid?
  end

  test "creating an entity creates its wallet" do
    assert_difference "Wallet.count", 1 do
      Team.create!(name: "Beta Team")
    end
    assert Team.find_by!(name: "Beta Team").wallet.present?
  end
end
