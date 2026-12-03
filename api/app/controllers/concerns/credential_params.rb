module CredentialParams
  CREDENTIALS = %i[email_address password].freeze

  private
    def credential_params(key)
      credentials = params.expect(key => CREDENTIALS)
      malformed = CREDENTIALS.find { |name| malformed_text?(params[key][name]) }
      raise ActionController::ParameterMissing.new(malformed) if malformed

      credentials.to_h.symbolize_keys
    end

    def malformed_text?(value)
      return false if value.nil?

      !value.is_a?(String) || !value.valid_encoding? || value.include?("\0")
    end
end
