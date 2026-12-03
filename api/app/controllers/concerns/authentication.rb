module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private
    def require_authentication
      resume_session || request_authentication
    end

    def resume_session
      Current.session ||= find_session_by_cookie
    end

    def find_session_by_cookie
      Session.find_active_by_token(cookies[:session_id])
    end

    def request_authentication
      render_error :unauthorized, :unauthenticated
    end

    def start_new_session_for(user)
      Current.session = user.sessions.create!(user_agent: request.user_agent)
      cookies[:session_id] = {
        value: Current.session.token,
        expires: Current.session.expires_at,
        httponly: true,
        same_site: :lax,
        secure: Rails.env.production?
      }
    end

    def terminate_session
      Current.session.destroy!
      cookies.delete(:session_id)
    end
end
