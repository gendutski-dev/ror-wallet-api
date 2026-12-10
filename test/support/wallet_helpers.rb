# frozen_string_literal: true

module WalletHelpers
  # The owner is created via the model, so the wallet is also created (Walletable after_create).
  def create_wallet
    Team.create!(name: "Team #{SecureRandom.hex(6)}").wallet
  end

  # Fill the initial balance via record credit.
  def fund!(wallet, amount)
    CreditTransaction.create!(target_wallet: wallet, amount: amount)
  end
end
