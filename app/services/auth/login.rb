module Auth
  class Login
    Result = Struct.new(:session, :token, :error_code, :errors, keyword_init: true) do
      def success? = error_code.nil?
      def record = session
    end

    def self.call(**kwargs) = new(**kwargs).call

    def initialize(email:, password:)
      @email    = email.to_s.strip.downcase
      @password = password.to_s
    end

    def call
      user = User.authenticate_by(email: @email, password: @password)
      return failure unless user

      session, token = Session.issue_for(user)
      Result.new(session: session, token: token, errors: [])
    end

    private

      def failure
        Result.new(error_code: :invalid_credentials, errors: [ "Invalid email or password" ])
      end
  end
end
