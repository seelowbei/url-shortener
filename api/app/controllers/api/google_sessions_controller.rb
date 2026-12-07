class Api::GoogleSessionsController < Api::BaseController
  include CredentialParams

  prepend_before_action :render_not_found, unless: :google_login_enabled?
  prepend_before_action :no_store
  allow_unauthenticated_access
  rate_limit to: 10, within: 3.minutes, only: :create, by: :client_ip_digest

  def create
    result = Users::GoogleSignIn.call(**credential_params(:google, %i[credential]), legal_accepted: params[:google][:legal_accepted] == true)

    if result.success?
      start_new_session_for result.value.user
      render json: UserResource.new(result.value.user).to_h.merge(password_removed: result.value.password_removed),
        status: :created
    else
      render_google_failure(result)
    end
  end

  private
    def google_login_enabled?
      Rails.configuration.x.google_client_id.present?
    end

    def render_google_failure(result)
      case result.error
      when :invalid_credential then render_error :unauthorized, :invalid_google_credential
      when :account_exists then render_error :conflict, :google_account_exists
      else render_failure(result)
      end
    end
end
