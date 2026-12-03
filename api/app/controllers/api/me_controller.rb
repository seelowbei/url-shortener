class Api::MeController < Api::BaseController
  include CredentialParams

  prepend_before_action :no_store
  rate_limit to: 10, within: 1.hour, only: :destroy, by: -> { rate_limit_digest(Current.user.id.to_s) }

  def show
    render json: UserResource.new(Current.user).serialize
  end

  def destroy
    result = Users::Destroy.call(user: Current.user, **credential_params(:account, %i[password google_credential]))

    if result.success?
      delete_session_cookie
      head :no_content
    else
      render_failure(result)
    end
  end
end
