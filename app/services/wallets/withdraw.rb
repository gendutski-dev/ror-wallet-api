# frozen_string_literal: true

module Wallets
  # Debit: source = wallet, target = nil. Lock wallet, balance must be sufficient.
  class Withdraw < BaseOperation
    def initialize(wallet:, amount:, description: nil, reference: nil)
      super(amount: amount, description: description, reference: reference)
      @wallet = wallet
    end

    private

      def transaction_class = DebitTransaction
      def source_wallet_id = @wallet&.id
      def lock_ids = [ @wallet.id ]

      def wallet_errors
        @wallet.is_a?(Wallet) ? {} : { wallet: [ "is required" ] }
      end
  end
end
