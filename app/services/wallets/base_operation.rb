# frozen_string_literal: true

module Wallets
  # Shared Deposit / Withdraw / Transfer framework.
  #
  # Flow:
  # 1. Input validation (amount, wallet) -> :validation_failed
  # 2. Check reference outside lock (fast path) -> replay (200) / :reference_conflict
  # 3. DB transaction:
  #    a. Lock wallet (sort by ID, prevent deadlock)
  #    b. Check reference again (newly committed parallel request)
  #    c. Check source balance -> :insufficient_balance
  #    d. Create transaction record
  # 4. Race on reference captured by unique index (RecordNotUnique) -> Treat as duplicate
  class BaseOperation
    AMOUNT_FORMAT = /\A\d{1,18}(\.\d{1,2})?\z/ # decimal(20,2), maximum 2 decimal digits

    def self.call(**kwargs) = new(**kwargs).call

    def initialize(amount:, description: nil, reference: nil)
      @amount      = parse_amount(amount)
      @description = description.to_s.strip.presence
      @reference   = reference.to_s.strip.presence
    end

    def call
      errors = input_errors
      return invalid_input(errors) if errors.any?

      replay_result || perform
    rescue ActiveRecord::RecordNotUnique
      # Two requests with the same reference: the loser is rejected by the unique index.
      replay_result || raise
    rescue ActiveRecord::RecordInvalid => e
      invalid_input(e.record.errors.to_hash)
    end

    private

      # --- hook for subclass -------------------------------------------------

      def transaction_class = raise(NotImplementedError)
      def source_wallet_id = nil
      def target_wallet_id = nil
      def lock_ids = []
      def wallet_errors = {}

      # --- main flow ----------------------------------------------------------

      def perform
        ActiveRecord::Base.transaction do
          locked = lock_wallets
          next missing_wallet_result if locked.size != lock_ids.size

          replay = replay_result
          next replay if replay

          shortage = insufficient_balance_result(locked)
          next shortage if shortage

          ServiceResult.success(create_transaction!, created: true)
        end
      end

      def lock_wallets
        return {} if lock_ids.empty?

        Wallet.lock.where(id: lock_ids).order(:id).index_by(&:id)
      end

      def create_transaction!
        transaction_class.create!(
          source_wallet_id: source_wallet_id,
          target_wallet_id: target_wallet_id,
          amount:           @amount,
          description:      @description,
          reference:        @reference
        )
      end

      # --- validation ------------------------------------------------------------

      def input_errors
        errors          = {}
        errors[:amount] = [ "must be a positive number with at most 2 decimal places" ] if @amount.nil? || !@amount.positive?
        errors.merge(wallet_errors)
      end

      def parse_amount(raw)
        str = case raw
                when BigDecimal then raw.to_s("F")
                when Numeric, String then raw.to_s.strip
        end
        return unless str&.match?(AMOUNT_FORMAT)

        BigDecimal(str)
      end

      def invalid_input(errors)
        message = errors.map { |field, msgs| "#{field} #{Array(msgs).join(', ')}" }.join("; ")
        ServiceResult.failure(:validation_failed, message, details: errors)
      end

      def missing_wallet_result
        ServiceResult.failure(:wallet_not_found, "Wallet not found")
      end

      # --- balance ---------------------------------------------------------------

      def insufficient_balance_result(locked)
        return unless source_wallet_id

        balance = locked.fetch(source_wallet_id).balance
        return if balance >= @amount

        ServiceResult.failure(
          :insufficient_balance, "Insufficient balance",
          details: { balance: decimal_string(balance), amount: decimal_string(@amount) }
        )
      end

      def decimal_string(value)
        int, dec = value.round(2).to_s("F").split(".")
        "#{int}.#{dec.to_s.ljust(2, '0')}"
      end

      # --- idempotence ---------------------------------------------------------

      def replay_result
        return unless @reference

        existing = ::Transaction.find_by(reference: @reference)
        return unless existing

        if same_parameters?(existing)
          ServiceResult.success(existing, created: false)
        else
          ServiceResult.failure(
            :reference_conflict, "Reference already used with different parameters",
            details: { reference: @reference }
          )
        end
      end

      # "same parameters" = type, wallet, amount
      def same_parameters?(existing)
        existing.type == transaction_class.name &&
          existing.source_wallet_id == source_wallet_id &&
          existing.target_wallet_id == target_wallet_id &&
          existing.amount == @amount
      end
  end
end
