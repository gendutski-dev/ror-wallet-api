class CreateTransactions < ActiveRecord::Migration[8.0]
  def change
    create_table :transactions do |t|
      t.string :type, null: false
      t.references :source_wallet, foreign_key: { to_table: :wallets }, null: true
      t.references :target_wallet, foreign_key: { to_table: :wallets }, null: true
      t.decimal :amount, precision: 20, scale: 2, null: false
      t.string :description
      t.string :reference
      t.timestamps

      t.check_constraint "amount > 0", name: "transactions_amount_positive"
      t.check_constraint <<~SQL.squish, name: "transactions_wallets_match_type"
        (type = 'CreditTransaction' AND source_wallet_id IS NULL AND target_wallet_id IS NOT NULL) OR
        (type = 'DebitTransaction' AND source_wallet_id IS NOT NULL AND target_wallet_id IS NULL) OR
        (type = 'TransferTransaction' AND source_wallet_id IS NOT NULL
          AND target_wallet_id IS NOT NULL AND source_wallet_id <> target_wallet_id)
      SQL
    end
    add_index :transactions, :reference, unique: true, where: "reference IS NOT NULL"
  end
end
