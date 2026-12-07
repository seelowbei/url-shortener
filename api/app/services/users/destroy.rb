module Users
  class Destroy < ApplicationService
    def initialize(user:, password: nil, google_credential: nil)
      @user = user
      @password = password
      @google_credential = google_credential
    end

    def call
      confirmation = confirm
      return confirmation if confirmation.failure?

      user.close_account!
      success
    end

    private
      attr_reader :user, :password, :google_credential

      def confirm
        if user.password_digest.present?
          confirm_password
        else
          confirm_google
        end
      end

      def confirm_password
        return failure(:confirmation_failed) if password.to_s.empty?
        return failure(:confirmation_failed) if password.bytesize > ActiveModel::SecurePassword::MAX_PASSWORD_LENGTH_ALLOWED

        user.authenticate(password) ? success : failure(:confirmation_failed)
      end

      def confirm_google
        return failure(:confirmation_failed) if google_credential.to_s.empty?

        verification = Google::IdTokenVerifier.call(google_credential)
        return failure(:unavailable) if verification.error == :unavailable
        return failure(:confirmation_failed) if verification.failure?

        verification.value.uid == user.google_uid ? success : failure(:confirmation_failed)
      end
  end
end
