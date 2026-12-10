# frozen_string_literal: true

require "test_helper"
require "support/wallet_helpers"

class Wallets::DepositTest < ActiveSupport::TestCase
  include WalletHelpers

  setup { @wallet = create_wallet }

  test "creates a CreditTransaction and increases the balance" do
    result = nil
    assert_difference -> { CreditTransaction.count }, 1 do
      result = Wallets::Deposit.call(wallet: @wallet, amount: "150000.50", description: "top up")
    end

    assert result.success?
    assert result.created?
    assert_instance_of CreditTransaction, result.record
    assert_nil result.record.source_wallet_id
    assert_equal @wallet.id, result.record.target_wallet_id
    assert_equal BigDecimal("150000.50"), @wallet.balance
  end

  test "accepts numeric amounts (JSON numbers arrive as Integer/Float)" do
    assert Wallets::Deposit.call(wallet: @wallet, amount: 10).success?
    assert Wallets::Deposit.call(wallet: @wallet, amount: 10.5).success?
    assert_equal BigDecimal("20.5"), @wallet.balance
  end

  [ nil, "", 0, "0", -5, "-5", "abc", "1.234", "1e3", 0.001, "1" * 19 ].each do |bad|
    test "rejects invalid amount #{bad.inspect}" do
      result = nil
      assert_no_difference -> { Transaction.count } do
        result = Wallets::Deposit.call(wallet: @wallet, amount: bad)
      end

      assert result.failure?
      assert_equal :validation_failed, result.error_code
      assert result.details.key?(:amount)
    end
  end

  test "rejects a missing wallet" do
    result = Wallets::Deposit.call(wallet: nil, amount: 10)
    assert_equal :validation_failed, result.error_code
    assert result.details.key?(:wallet)
  end

  test "same reference and same parameters returns the existing transaction (idempotent)" do
    first = Wallets::Deposit.call(wallet: @wallet, amount: "100.00", reference: "dep-1")

    second = nil
    assert_no_difference -> { Transaction.count } do
      second = Wallets::Deposit.call(wallet: @wallet, amount: "100", reference: "dep-1")
    end

    assert first.created?
    assert second.success?
    assert_not second.created?
    assert_equal first.record.id, second.record.id
    assert_equal BigDecimal("100"), @wallet.balance
  end

  test "same reference with a different amount is a reference_conflict" do
    Wallets::Deposit.call(wallet: @wallet, amount: "100.00", reference: "dep-2")

    result = nil
    assert_no_difference -> { Transaction.count } do
      result = Wallets::Deposit.call(wallet: @wallet, amount: "200.00", reference: "dep-2")
    end

    assert_equal :reference_conflict, result.error_code
    assert_equal BigDecimal("100"), @wallet.balance
  end

  test "same reference with a different wallet is a reference_conflict" do
    Wallets::Deposit.call(wallet: @wallet, amount: "100.00", reference: "dep-3")

    result = Wallets::Deposit.call(wallet: create_wallet, amount: "100.00", reference: "dep-3")

    assert_equal :reference_conflict, result.error_code
  end

  test "reference already used by another transaction type is a reference_conflict" do
    fund!(@wallet, 500)
    Wallets::Withdraw.call(wallet: @wallet, amount: 100, reference: "shared-ref")

    result = Wallets::Deposit.call(wallet: @wallet, amount: 100, reference: "shared-ref")

    assert_equal :reference_conflict, result.error_code
  end

  test "requests without reference are never deduplicated" do
    assert_difference -> { Transaction.count }, 2 do
      2.times { Wallets::Deposit.call(wallet: @wallet, amount: 10) }
    end
  end

  test "a unique-index race on reference is treated as a duplicate" do
    existing = Wallets::Deposit.call(wallet: @wallet, amount: 25, reference: "race-1").record

    # Simulate a losing-race request: pre-check (outside and inside the transaction)
    # Sees nothing, then the INSERT is rejected by the unique index; the third check
    # (in rescue) only then sees the winning record.
    op                                                   = Wallets::Deposit.new(wallet: @wallet, amount: 25, reference: "race-1")
    calls                                                = 0
    original                                             = op.method(:replay_result)
    op.define_singleton_method(:replay_result) { (calls += 1) <= 2 ? nil : original.call }

    result = nil
    assert_no_difference -> { Transaction.count } do
      result = op.call
    end

    assert result.success?
    assert_not result.created?
    assert_equal existing.id, result.record.id
  end

  test "model validation errors become validation_failed" do
    invalid = ActiveRecord::RecordInvalid.new(CreditTransaction.new.tap { |t| t.errors.add(:base, "bad") })

    CreditTransaction.stub(:create!, ->(*, **) { raise invalid }) do
      result = Wallets::Deposit.call(wallet: @wallet, amount: 10)
      assert_equal :validation_failed, result.error_code
    end
  end
end
