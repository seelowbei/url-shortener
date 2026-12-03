class Api::PasswordsController < Api::BaseController
  include CredentialParams

  prepend_before_action :no_store
  rate_limit to: 10, within: 1.hour, by: -> { rate_limit_digest(Current.user.id.to_s) }

  def update
    result = Users::ChangePassword.call(
      user: Current.user, **credential_params(:password_change, %i[current_password password])
    )

    if result.success?
      start_new_session_for result.value
      head :no_content
    else
      render_failure(result)
    end
  end
end
