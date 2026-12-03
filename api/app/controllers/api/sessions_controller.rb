class Api::SessionsController < Api::BaseController
  include CredentialParams

  prepend_before_action :no_store
  allow_unauthenticated_access only: :create
  rate_limit to: 10, within: 3.minutes, only: :create, by: :client_ip_digest
  rate_limit to: 10, within: 1.hour, only: :create, by: :login_email_digest, name: "email", if: :login_email

  def create
    user = User.find_by_credentials(**credential_params(:session))

    if user
      start_new_session_for user
      render json: UserResource.new(user).serialize, status: :created
    else
      render_error :unauthorized, :invalid_credentials
    end
  end

  def destroy
    terminate_session
    head :no_content
  end

  private
    def login_email
      credential_email(:session)
    end

    def login_email_digest
      account_rate_limit_digest(login_email)
    end
end
