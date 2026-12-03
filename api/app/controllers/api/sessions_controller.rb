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
      credentials = params[:session]
      email = credentials[:email] if credentials.is_a?(ActionController::Parameters)
      User.normalize_value_for(:email, email) if email.is_a?(String) && email.valid_encoding?
    end

    def login_email_digest
      rate_limit_digest(login_email)
    end
end
