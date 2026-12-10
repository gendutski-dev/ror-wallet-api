class Transaction < ApplicationRecord
  TYPES = %w[CreditTransaction DebitTransaction TransferTransaction].freeze

  belongs_to :source_wallet, class_name: "Wallet", optional: true
  belongs_to :target_wallet, class_name: "Wallet", optional: true

  validates :type, inclusion: { in: TYPES }
  validates :amount, numericality: { greater_than: 0 }
  validate :amount_has_at_most_two_decimals

  # Append-only: records that have been saved cannot be changed/deleted
  def readonly?
    !new_record?
  end

  private

    def amount_has_at_most_two_decimals
      raw = amount_before_type_cast
      return if raw.blank?

      value = BigDecimal(raw.to_s, exception: false)
      errors.add(:amount, "must have at most 2 decimal places") if value && value != value.round(2)
    end

    def source_wallet_has_enough_balance
      return if source_wallet.nil? || amount.nil?

      if source_wallet.balance < amount
        errors.add(:amount, "exceeds available balance")
      end
    end
end
