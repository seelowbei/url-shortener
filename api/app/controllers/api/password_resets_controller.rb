class Api::PasswordResetsController < Api::BaseController
  include CredentialParams

  prepend_before_action :no_store
  allow_unauthenticated_access
  rate_limit to: 10, within: 3.minutes, only: :create, by: :client_ip_digest, name: "create"
  rate_limit to: 3, within: 1.hour, only: :create, by: :reset_email_digest, name: "email", if: :reset_email
  rate_limit to: 10, within: 3.minutes, only: :update, by: :client_ip_digest, name: "update"

  def create
    email = credential_params(:password_reset, %i[email])[:email]
    user = User.find_by(email:) unless email.to_s.empty?
    PasswordsMailer.with(user:).reset.deliver_later if user
    head :accepted
  end

  def update
    result = Users::ResetPassword.call(**credential_params(:password_reset, %i[token password]))

    if result.success?
      head :no_content
    else
      render_failure(result)
    end
  end

  private
    def reset_email
      credential_email(:password_reset)
    end

    def reset_email_digest
      account_rate_limit_digest(reset_email)
    end
end
