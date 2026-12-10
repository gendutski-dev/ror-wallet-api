# frozen_string_literal: true

require "test_helper"
require "support/wallet_helpers"

class Wallets::TransferTest < ActiveSupport::TestCase
  include WalletHelpers

  setup do
    @source = create_wallet
    @target = create_wallet
    fund!(@source, 100)
  end

  def transfer(amount, **opts)
    Wallets::Transfer.call(source_wallet: @source, target_wallet: @target, amount: amount, **opts)
  end

  test "moves money from source to target" do
    result = nil
    assert_difference -> { TransferTransaction.count }, 1 do
      result = transfer("40.50", description: "split bill")
    end

    assert result.success?
    assert result.created?
    assert_instance_of TransferTransaction, result.record
    assert_equal @source.id, result.record.source_wallet_id
    assert_equal @target.id, result.record.target_wallet_id
    assert_equal BigDecimal("59.5"), @source.balance
    assert_equal BigDecimal("40.5"), @target.balance
  end

  test "total balance is conserved" do
    transfer(33.33)
    assert_equal BigDecimal("100"), @source.balance + @target.balance
  end

  test "rejects when the source balance is insufficient and writes nothing" do
    result = nil
    assert_no_difference -> { Transaction.count } do
      result = transfer("100.01")
    end

    assert_equal :insufficient_balance, result.error_code
    assert_equal BigDecimal("100"), @source.balance
    assert_equal BigDecimal("0"), @target.balance
  end

  test "rejects transfer to the same wallet" do
    result = nil
    assert_no_difference -> { Transaction.count } do
      result = Wallets::Transfer.call(source_wallet: @source, target_wallet: @source, amount: 10)
    end

    assert_equal :validation_failed, result.error_code
    assert result.details.key?(:target_wallet)
  end

  test "rejects missing wallets" do
    r1 = Wallets::Transfer.call(source_wallet: nil, target_wallet: @target, amount: 10)
    r2 = Wallets::Transfer.call(source_wallet: @source, target_wallet: nil, amount: 10)

    assert_equal :validation_failed, r1.error_code
    assert r1.details.key?(:source_wallet)
    assert_equal :validation_failed, r2.error_code
    assert r2.details.key?(:target_wallet)
  end

  [ nil, 0, -1, "abc", "1.999" ].each do |bad|
    test "rejects invalid amount #{bad.inspect}" do
      assert_no_difference -> { Transaction.count } do
        assert_equal :validation_failed, transfer(bad).error_code
      end
    end
  end

  test "duplicate reference returns the existing transfer and moves money once" do
    first  = transfer(25, reference: "tr-1")
    second = transfer(25, reference: "tr-1")

    assert first.created?
    assert second.success?
    assert_not second.created?
    assert_equal first.record.id, second.record.id
    assert_equal BigDecimal("75"), @source.balance
    assert_equal BigDecimal("25"), @target.balance
  end

  test "replay wins over the balance check" do
    transfer(100, reference: "tr-2")

    again = transfer(100, reference: "tr-2")

    assert again.success?
    assert_not again.created?
  end

  test "same reference with a different target is a reference_conflict" do
    transfer(10, reference: "tr-3")

    result = Wallets::Transfer.call(
      source_wallet: @source, target_wallet: create_wallet, amount: 10, reference: "tr-3"
    )

    assert_equal :reference_conflict, result.error_code
    assert_equal BigDecimal("90"), @source.balance
  end

  test "model validation errors become validation_failed and nothing is written" do
    invalid = ActiveRecord::RecordInvalid.new(TransferTransaction.new.tap { |t| t.errors.add(:base, "bad") })

    assert_no_difference -> { Transaction.count } do
      TransferTransaction.stub(:create!, ->(*, **) { raise invalid }) do
        assert_equal :validation_failed, transfer(10).error_code
      end
    end
  end

  test "rolls back everything written inside the DB transaction when an error is raised" do
    boom = lambda do |*_args, **_kwargs|
      CreditTransaction.create!(target_wallet_id: @target.id, amount: 5)
      raise "boom"
    end

    assert_no_difference -> { Transaction.count } do
      TransferTransaction.stub(:create!, boom) do
        assert_raises(RuntimeError) { transfer(10) }
      end
    end
    assert_equal BigDecimal("100"), @source.balance
    assert_equal BigDecimal("0"), @target.balance
  end
end
