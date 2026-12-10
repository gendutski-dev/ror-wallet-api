class DebitTransaction < Transaction
  validates :source_wallet, presence: true
  validates :target_wallet, absence: true
  validate :source_wallet_has_enough_balance, on: :create
end
