module CredentialParams
  CREDENTIALS = %i[email password].freeze

  private
    def credential_params(key, names = CREDENTIALS)
      credentials = params.expect(key => names)
      malformed = names.find { |name| malformed_text?(params[key][name]) }
      raise ActionController::ParameterMissing.new(malformed) if malformed

      credentials.to_h.symbolize_keys
    end

    def credential_email(key)
      credentials = params[key]
      email = credentials[:email] if credentials.is_a?(ActionController::Parameters)
      User.normalize_value_for(:email, email) if email.is_a?(String) && email.valid_encoding?
    end

    def malformed_text?(value)
      return false if value.nil?

      !value.is_a?(String) || !value.valid_encoding? || value.include?("\0")
    end
end
