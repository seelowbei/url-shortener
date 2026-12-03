module Users
  class ResetPassword < ApplicationService
    def initialize(token: nil, password: nil)
      @token = token
      @password = password
    end

    def call
      user = User.find_by_password_reset_token(token) unless token.to_s.empty?
      return failure(:invalid_token) unless user
      return failure(:invalid, user) unless change_password(user)

      PasswordsMailer.with(user:).changed.deliver_later
      success(user)
    end

    private
      attr_reader :token, :password

      def change_password(user)
        if password.to_s.empty?
          user.errors.add(:password, :blank)
          return false
        end

        user.password = password
        User.transaction do
          user.save && user.sessions.delete_all
        end
      end
  end
end
