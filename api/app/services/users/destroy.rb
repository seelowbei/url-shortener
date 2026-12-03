module Users
  class Destroy < ApplicationService
    def initialize(user:, password: nil, google_credential: nil)
      @user = user
      @password = password
      @google_credential = google_credential
    end

    def call
      return failure(:demo_account) if user.demo?

      confirmation = confirm
      return confirmation if confirmation.failure?

      User.transaction do
        user.lock!
        now = Time.current
        user.links.update_all(deleted_at: now, user_id: nil, destination_url: "", updated_at: now)
        user.sessions.delete_all
        user.destroy!
      end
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
