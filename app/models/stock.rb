class Stock < ApplicationRecord
  include Walletable

  validates :name, presence: true
  validates :symbol, presence: true, uniqueness: true
end
