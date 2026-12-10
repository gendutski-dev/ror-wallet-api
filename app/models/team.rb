class Team < ApplicationRecord
  include Walletable

  validates :name, presence: true, uniqueness: true
end
