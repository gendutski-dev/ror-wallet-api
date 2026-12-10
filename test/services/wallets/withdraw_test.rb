# frozen_string_literal: true

require "test_helper"
require "support/wallet_helpers"

class Wallets::WithdrawTest < ActiveSupport::TestCase
  include WalletHelpers

  setup do
    @wallet = create_wallet
    fund!(@wallet, 100)
  end

  test "creates a DebitTransaction and decreases the balance" do
    result = nil
    assert_difference -> { DebitTransaction.count }, 1 do
      result = Wallets::Withdraw.call(wallet: @wallet, amount: "30.25", description: "cash out")
    end

    assert result.success?
    assert result.created?
    assert_instance_of DebitTransaction, result.record
    assert_equal @wallet.id, result.record.source_wallet_id
    assert_nil result.record.target_wallet_id
    assert_equal BigDecimal("69.75"), @wallet.balance
  end

  test "can withdraw the exact balance" do
    assert Wallets::Withdraw.call(wallet: @wallet, amount: "100.00").success?
    assert_equal BigDecimal("0"), @wallet.balance
  end

  test "rejects when the balance is insufficient and writes nothing" do
    result = nil
    assert_no_difference -> { Transaction.count } do
      result = Wallets::Withdraw.call(wallet: @wallet, amount: "100.01")
    end

    assert result.failure?
    assert_equal :insufficient_balance, result.error_code
    assert_equal({ balance: "100.00", amount: "100.01" }, result.details)
    assert_equal BigDecimal("100"), @wallet.balance
  end

  test "rejects withdrawing from an empty wallet" do
    result = Wallets::Withdraw.call(wallet: create_wallet, amount: 1)
    assert_equal :insufficient_balance, result.error_code
  end

  [ nil, 0, -1, "abc", "1.999" ].each do |bad|
    test "rejects invalid amount #{bad.inspect}" do
      result = nil
      assert_no_difference -> { Transaction.count } do
        result = Wallets::Withdraw.call(wallet: @wallet, amount: bad)
      end
      assert_equal :validation_failed, result.error_code
    end
  end

  test "duplicate reference does not debit twice" do
    first  = Wallets::Withdraw.call(wallet: @wallet, amount: 40, reference: "wd-1")
    second = Wallets::Withdraw.call(wallet: @wallet, amount: 40, reference: "wd-1")

    assert first.created?
    assert second.success?
    assert_not second.created?
    assert_equal first.record.id, second.record.id
    assert_equal BigDecimal("60"), @wallet.balance
  end

  test "replay wins over the balance check (retry after the balance was spent)" do
    Wallets::Withdraw.call(wallet: @wallet, amount: 100, reference: "wd-2")
    assert_equal BigDecimal("0"), @wallet.balance

    retry_result = Wallets::Withdraw.call(wallet: @wallet, amount: 100, reference: "wd-2")

    assert retry_result.success?, "retry must return the original transaction, not insufficient_balance"
    assert_not retry_result.created?
  end

  test "same reference with a different amount is a reference_conflict" do
    Wallets::Withdraw.call(wallet: @wallet, amount: 10, reference: "wd-3")

    result = Wallets::Withdraw.call(wallet: @wallet, amount: 20, reference: "wd-3")

    assert_equal :reference_conflict, result.error_code
    assert_equal BigDecimal("90"), @wallet.balance
  end

  test "rolls back everything written inside the DB transaction when an error is raised" do
    boom = lambda do |*_args, **_kwargs|
      CreditTransaction.create!(target_wallet_id: @wallet.id, amount: 5)
      raise "boom"
    end

    assert_no_difference -> { Transaction.count } do
      DebitTransaction.stub(:create!, boom) do
        assert_raises(RuntimeError) { Wallets::Withdraw.call(wallet: @wallet, amount: 10) }
      end
    end
    assert_equal BigDecimal("100"), @wallet.balance
  end
end
