require "test_helper"

class TransactionTest < ActiveSupport::TestCase
  test "credit requires target wallet and no source wallet" do
    assert CreditTransaction.new(target_wallet: wallets(:user_wallet), amount: 100).valid?
    assert_not CreditTransaction.new(amount: 100).valid?
    assert_not CreditTransaction.new(source_wallet: wallets(:second_user_wallet), target_wallet: wallets(:user_wallet), amount: 100).valid?
  end

  test "debit requires source wallet and no target wallet" do
    CreditTransaction.create!(target_wallet: wallets(:user_wallet), amount: 100)

    assert DebitTransaction.new(source_wallet: wallets(:user_wallet), amount: 50).valid?
    assert_not DebitTransaction.new(amount: 50).valid?
    assert_not DebitTransaction.new(source_wallet: wallets(:user_wallet), target_wallet: wallets(:second_user_wallet), amount: 50).valid?
  end

  test "transfer requires both wallets and they must differ" do
    CreditTransaction.create!(target_wallet: wallets(:user_wallet), amount: 100)

    assert TransferTransaction.new(source_wallet: wallets(:user_wallet), target_wallet: wallets(:second_user_wallet), amount: 10).valid?
    assert_not TransferTransaction.new(source_wallet: wallets(:user_wallet), amount: 10).valid?
    assert_not TransferTransaction.new(source_wallet: wallets(:user_wallet), target_wallet: wallets(:user_wallet), amount: 10).valid?
  end

  test "debit and transfer are rejected when balance is insufficient" do
    CreditTransaction.create!(target_wallet: wallets(:user_wallet), amount: 100)

    assert_not DebitTransaction.new(source_wallet: wallets(:user_wallet), amount: 100.01).valid?
    assert_not TransferTransaction.new(source_wallet: wallets(:user_wallet), target_wallet: wallets(:second_user_wallet), amount: 100.01).valid?
    assert DebitTransaction.new(source_wallet: wallets(:user_wallet), amount: 100).valid?
  end

  test "amount must be positive and have at most 2 decimals" do
    assert_not CreditTransaction.new(target_wallet: wallets(:user_wallet), amount: 0).valid?
    assert_not CreditTransaction.new(target_wallet: wallets(:user_wallet), amount: -5).valid?
    assert_not CreditTransaction.new(target_wallet: wallets(:user_wallet), amount: "10.555").valid?
    assert CreditTransaction.new(target_wallet: wallets(:user_wallet), amount: "10.55").valid?
  end

  test "persisted transactions are read only" do
    tx = CreditTransaction.create!(target_wallet: wallets(:user_wallet), amount: 100)

    assert_raises(ActiveRecord::ReadOnlyRecord) { tx.update!(description: "changed") }
    assert_raises(ActiveRecord::ReadOnlyRecord) { tx.destroy }
  end

  test "database rejects a credit that has a source wallet" do
    assert_raises(ActiveRecord::StatementInvalid) do
      Transaction.transaction(requires_new: true) do
        Transaction.insert_all!([ {
          type:             "CreditTransaction",
          source_wallet_id: wallets(:second_user_wallet).id,
          target_wallet_id: wallets(:user_wallet).id,
          amount:           10
        } ])
      end
    end
  end
end
