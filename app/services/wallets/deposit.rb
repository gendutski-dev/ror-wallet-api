# frozen_string_literal: true

module Wallets
  # Credit: source = nil, target = wallet. No need to lock (balance only increases);
  # duplicate references are handled by unique index.
  class Deposit < BaseOperation
    def initialize(wallet:, amount:, description: nil, reference: nil)
      super(amount: amount, description: description, reference: reference)
      @wallet = wallet
    end

    private

      def transaction_class = CreditTransaction
      def target_wallet_id = @wallet&.id

      def wallet_errors
        @wallet.is_a?(Wallet) ? {} : { wallet: [ "is required" ] }
      end
  end
end
