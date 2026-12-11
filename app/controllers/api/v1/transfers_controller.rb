module Api
  module V1
    class TransfersController < ApplicationController
      def create
        source = Wallet.find(params.require(:source_wallet_id))
        target = Wallet.find(params.require(:target_wallet_id))

        result = Wallets::Transfer.call(
          source_wallet: source,
          target_wallet: target,
          amount:        params[:amount],
          description:   params[:description],
          reference:     params[:reference].presence
        )
        render_transaction_result(result)
      end
    end
  end
end
