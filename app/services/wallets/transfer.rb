# frozen_string_literal: true

module Wallets
  # Transfer: source -> target. Both wallets are locked sequentially by ID (to prevent deadlocks
  # for simultaneous transfers A->B and B->A).
  class Transfer < BaseOperation
    def initialize(source_wallet:, target_wallet:, amount:, description: nil, reference: nil)
      super(amount: amount, description: description, reference: reference)
      @source = source_wallet
      @target = target_wallet
    end

    private

      def transaction_class = TransferTransaction
      def source_wallet_id = @source&.id
      def target_wallet_id = @target&.id
      def lock_ids = [ @source.id, @target.id ].sort

      def wallet_errors
        errors                 = {}
        errors[:source_wallet] = [ "is required" ] unless @source.is_a?(Wallet)
        errors[:target_wallet] = [ "is required" ] unless @target.is_a?(Wallet)
        if errors.empty? && @source.id == @target.id
          errors[:target_wallet] = [ "must be different from source wallet" ]
        end
        errors
      end
  end
end
