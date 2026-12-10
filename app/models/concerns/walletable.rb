module Walletable
  extend ActiveSupport::Concern

  included do
    has_one :wallet, as: :owner, dependent: :restrict_with_error
    after_create :create_wallet!
  end
end
