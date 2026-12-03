module Users
  class ChangePassword < ApplicationService
    def initialize(user:, current_password: nil, password: nil)
      @user = user
      @current_password = current_password
      @password = password
    end

    def call
      return failure(:confirmation_failed) unless current_password_matches?
      return failure(:invalid, user) unless change_password

      PasswordsMailer.with(user:).changed.deliver_later
      success(user)
    end

    private
      attr_reader :user, :current_password, :password

      def current_password_matches?
        return false if user.password_digest.blank? || current_password.to_s.empty?
        return false if current_password.bytesize > ActiveModel::SecurePassword::MAX_PASSWORD_LENGTH_ALLOWED

        user.authenticate(current_password).present?
      end

      def change_password
        if password.to_s.empty?
          user.errors.add(:password, :blank)
          return false
        end

        if password == current_password
          user.errors.add(:password, :same_as_current)
          return false
        end

        user.password = password
        User.transaction do
          user.save && user.sessions.delete_all
        end
      end
  end
end
