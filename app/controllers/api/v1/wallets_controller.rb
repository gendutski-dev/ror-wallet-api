module Api
  module V1
    class WalletsController < ApplicationController
      DEFAULT_PER_PAGE = 20
      MAX_PER_PAGE     = 100

      before_action :set_wallet

      def show
        render_data(serialize_wallet(@wallet))
      end

      def transactions
        scope = Transaction.where(source_wallet_id: @wallet.id)
          .or(Transaction.where(target_wallet_id: @wallet.id))
          .order(id: :desc)

        page     = [ params[:page].to_i, 1 ].max
        per_page = params[:per_page].to_i
        per_page = DEFAULT_PER_PAGE if per_page < 1
        per_page = [ per_page, MAX_PER_PAGE ].min

        records = scope.offset((page - 1) * per_page).limit(per_page)

        render json: {
          data: records.map { |tx| serialize_transaction(tx) },
          meta: { page: page, per_page: per_page, total: scope.count }
        }
      end

      def deposit
        result = Wallets::Deposit.call(wallet: @wallet, **transaction_params)
        render_transaction_result(result)
      end

      def withdraw
        result = Wallets::Withdraw.call(wallet: @wallet, **transaction_params)
        render_transaction_result(result)
      end

      private

        def set_wallet
          @wallet = Wallet.find(params[:id])
        end

        def transaction_params
          {
            amount:      params[:amount],
            description: params[:description],
            reference:   params[:reference].presence
          }
        end
    end
  end
end
