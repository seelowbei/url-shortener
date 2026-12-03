class Api::SessionsController < Api::BaseController
  include CredentialParams

  allow_unauthenticated_access only: :create
  rate_limit to: 10, within: 3.minutes, only: :create, by: :client_ip_digest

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
end
