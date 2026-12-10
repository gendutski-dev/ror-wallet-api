# frozen_string_literal: true

require "test_helper"
require "support/wallet_helpers"

# Real DB transactions between connections are required, so transactional tests are disabled.
# Minimum test connection pool is 6 (threads = 4, plus the main test connection).
class Wallets::ConcurrencyTest < ActiveSupport::TestCase
  self.use_transactional_tests = false
  include WalletHelpers

  THREADS = 4

  setup do
    @teams = []
    Wallets::Deposit && Wallets::Withdraw && Wallets::Transfer # preload constants before the thread runs
  end

  teardown do
    wallet_ids = @teams.map { |t| t.wallet.id }
    Transaction.where(source_wallet_id: wallet_ids).or(Transaction.where(target_wallet_id: wallet_ids)).delete_all
    Wallet.where(id: wallet_ids).delete_all
    Team.where(id: @teams.map(&:id)).delete_all
  end

  def new_wallet
    team = Team.create!(name: "Team #{SecureRandom.hex(6)}")
    @teams << team
    team.wallet
  end

  def in_threads(count)
    results = Array.new(count)
    threads = Array.new(count) do |i|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection { results[i] = yield(i) }
      end
    end
    threads.each(&:join)
    results
  end

  test "parallel withdrawals never overdraw the wallet" do
    wallet = new_wallet
    fund!(wallet, 100)

    results = in_threads(THREADS) { Wallets::Withdraw.call(wallet: wallet, amount: 30) }

    assert_equal 3, results.count(&:success?)
    assert_equal [ :insufficient_balance ], results.select(&:failure?).map(&:error_code)
    assert_equal BigDecimal("10"), wallet.balance
  end

  test "parallel deposits with the same reference create exactly one transaction" do
    wallet = new_wallet

    results = in_threads(THREADS) { Wallets::Deposit.call(wallet: wallet, amount: 10, reference: "same-ref-#{wallet.id}") }

    assert results.all?(&:success?)
    assert_equal 1, results.count(&:created?)
    assert_equal 1, Transaction.where(reference: "same-ref-#{wallet.id}").count
    assert_equal BigDecimal("10"), wallet.balance
  end

  test "opposite transfers do not deadlock and conserve the total" do
    a = new_wallet
    b = new_wallet
    fund!(a, 100)
    fund!(b, 100)

    results = in_threads(THREADS) do |i|
      src, dst = i.even? ? [ a, b ] : [ b, a ]
      5.times.map { Wallets::Transfer.call(source_wallet: src, target_wallet: dst, amount: 1) }
    end

    assert results.flatten.all?(&:success?)
    assert_equal BigDecimal("200"), a.balance + b.balance
  end
end
