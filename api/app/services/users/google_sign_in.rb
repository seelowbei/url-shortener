module Users
  class GoogleSignIn < ApplicationService
    SignIn = Data.define(:user, :password_removed)

    def initialize(credential: nil, legal_accepted: false)
      @credential = credential
      @legal_accepted = legal_accepted
    end

    def call
      verification = Google::IdTokenVerifier.call(credential)
      return verification if verification.failure?

      identity = verification.value
      sign_in(identity)
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
      sign_in(identity)
    end

    private
      attr_reader :credential, :legal_accepted

      def sign_in(identity)
        user = User.find_by(google_uid: identity.uid)
        return sign_in_returning(user) if user

        user = User.find_by(email: identity.email)
        return create(identity) unless user
        return failure(:account_exists) unless identity.google_owns_email?

        link(user, identity)
      end

      def sign_in_returning(user)
        user.accept_legal_terms if legal_accepted
        success(SignIn.new(user:, password_removed: false))
      end

      def link(user, identity)
        password_removed = user.password_digest.present?
        User.transaction(requires_new: true) do
          user.update!(google_uid: identity.uid, password_digest: nil, **legal_acceptance)
          user.sessions.delete_all
        end
        success(SignIn.new(user:, password_removed:))
      end

      def create(identity)
        user = User.transaction(requires_new: true) { User.create!(email: identity.email, google_uid: identity.uid, **legal_acceptance) }
        UserMailer.with(user:).welcome.deliver_later
        success(SignIn.new(user:, password_removed: false))
      end

      def legal_acceptance
        legal_accepted ? { legal_accepted_at: Time.current } : {}
      end
  end
end
