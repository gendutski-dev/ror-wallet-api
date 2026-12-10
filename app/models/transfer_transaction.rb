class TransferTransaction < Transaction
  validates :source_wallet, :target_wallet, presence: true
  validate :wallets_must_differ
  validate :source_wallet_has_enough_balance, on: :create

  private

    def wallets_must_differ
      if source_wallet && source_wallet == target_wallet
        errors.add(:target_wallet, "must be different from source wallet")
      end
    end
end
