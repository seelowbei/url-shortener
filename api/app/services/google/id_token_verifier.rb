module Google
  class IdTokenVerifier < ApplicationService
    Identity = Data.define(:uid, :email)

    KEY_FETCH_ERRORS = [
      Google::Auth::IDTokens::KeySourceError, IOError, SocketError, SystemCallError, Timeout::Error,
      OpenSSL::SSL::SSLError, Net::ProtocolError
    ].freeze

    def initialize(credential, client_id: Rails.configuration.x.google_client_id)
      @credential = credential
      @client_id = client_id
    end

    def call
      return failure(:invalid_credential) if credential.to_s.empty? || client_id.blank?

      payload = Google::Auth::IDTokens.verify_oidc(credential, aud: client_id)
      return failure(:invalid_credential) unless verified_identity?(payload)

      success(Identity.new(uid: payload["sub"], email: payload["email"]))
    rescue Google::Auth::IDTokens::VerificationError
      failure(:invalid_credential)
    rescue *KEY_FETCH_ERRORS
      failure(:unavailable)
    end

    private
      attr_reader :credential, :client_id

      def verified_identity?(payload)
        payload["email_verified"] == true && payload["sub"].present? && payload["email"].present?
      end
  end
end
