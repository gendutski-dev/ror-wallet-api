# Seeds are idempotent: safe to run repeatedly (bin/rails db:seed).
#
# An account is created here because there is no sign-up (DESIGN.md section 10).
# The default password is for development/testing only. In production, setting SEED_PASSWORD is mandatory.

if Rails.env.production? && ENV["SEED_PASSWORD"].blank?
  abort "Set SEED_PASSWORD before running seeds in production."
end

password = ENV.fetch("SEED_PASSWORD", "password123")

# Wallet is created automatically by Walletable (after_create), so it is not created manually here.
alice = User.find_or_create_by!(email: "alice@example.com") do |u|
  u.name     = "Alice"
  u.password = password
end

bob = User.find_or_create_by!(email: "bob@example.com") do |u|
  u.name     = "Bob"
  u.password = password
end

team  = Team.find_or_create_by!(name: "Engineering")
stock = Stock.find_or_create_by!(symbol: "BMRI") { |s| s.name = "PT Bank Mandiri (Persero) Tbk" }

# The initial balance is determined by a credit transaction (the balance is not stored as an absolute number).
# `reference` creates an idempotent seed: the second path does not add to the balance.
{
  "seed-initial-alice" => [ alice.wallet, 1_000 ],
  "seed-initial-bob"   => [ bob.wallet,   500 ],
  "seed-initial-team"  => [ team.wallet,  2_000 ]
}.each do |reference, (wallet, amount)|
  CreditTransaction.find_or_create_by!(reference: reference) do |tx|
    tx.target_wallet = wallet
    tx.amount        = amount
    tx.description   = "Initial balance (seed)"
  end
end

puts "Seeded: users=#{User.count} teams=#{Team.count} stocks=#{Stock.count} transactions=#{Transaction.count}"
puts "Login: alice@example.com / bob@example.com (password: #{ENV['SEED_PASSWORD'].present? ? 'dari SEED_PASSWORD' : password})"
puts "Wallet ids: alice=#{alice.wallet.id} bob=#{bob.wallet.id} team=#{team.wallet.id} stock(BMRI)=#{stock.wallet.id}"
