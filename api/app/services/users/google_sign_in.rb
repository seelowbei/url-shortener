module Users
  class GoogleSignIn < ApplicationService
    SignIn = Data.define(:user, :password_removed)

    def initialize(credential: nil)
      @credential = credential
    end

    def call
      verification = Google::IdTokenVerifier.call(credential)
      return verification if verification.failure?

      identity = verification.value
      success(sign_in(identity))
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
      success(sign_in(identity))
    end

    private
      attr_reader :credential

      def sign_in(identity)
        user = User.find_by(google_uid: identity.uid)
        return SignIn.new(user:, password_removed: false) if user

        user = User.find_by(email: identity.email)
        return link(user, identity) if user

        create(identity)
      end

      def link(user, identity)
        password_removed = user.password_digest.present?
        User.transaction(requires_new: true) do
          user.update!(google_uid: identity.uid, password_digest: nil)
          user.sessions.delete_all
        end
        SignIn.new(user:, password_removed:)
      end

      def create(identity)
        user = User.transaction(requires_new: true) { User.create!(email: identity.email, google_uid: identity.uid) }
        UserMailer.with(user:).welcome.deliver_later
        SignIn.new(user:, password_removed: false)
      end
  end
end
