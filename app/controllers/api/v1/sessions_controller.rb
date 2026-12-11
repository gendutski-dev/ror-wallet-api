module Api
  module V1
    class SessionsController < ApplicationController
      skip_before_action :authenticate!, only: :create

      def create
        result = Auth::Login.call(email: params[:email], password: params[:password])
        return render_service_error(result) unless result.success?

        user = result.record.user
        render_data(
          {
            token:      result.token,
            expires_at: result.record.expires_at.iso8601,
            user:       { id: user.id, name: user.name, email: user.email }
          },
          status: :created
        )
      end

      def destroy
        Current.session.destroy!
        render_data({ logged_out: true })
      end
    end
  end
end
