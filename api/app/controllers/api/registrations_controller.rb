class Api::RegistrationsController < Api::BaseController
  include CredentialParams

  prepend_before_action :no_store
  allow_unauthenticated_access only: :create
  rate_limit to: 10, within: 3.minutes, only: :create, by: :client_ip_digest

  def create
    result = Users::Register.call(**credential_params(:user))

    if result.success?
      start_new_session_for result.value
      render json: UserResource.new(result.value).serialize, status: :created
    else
      render_failure(result)
    end
  end
end
