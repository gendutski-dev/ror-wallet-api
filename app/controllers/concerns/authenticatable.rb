module Authenticatable
  extend ActiveSupport::Concern

  included do
    before_action :authenticate!
  end

  private

    def authenticate!
      session = Session.find_active_by_token(bearer_token)
      return render_error(:unauthorized, "unauthorized", "Invalid or missing token") unless session

      now             = Time.current
      session.update_columns(last_used_at: now, updated_at: now)
      Current.session = session
    end

    def bearer_token
      request.headers["Authorization"].to_s.match(/\ABearer\s+(\S+)\z/i)&.captures&.first
    end
end
