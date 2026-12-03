module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end

    def allow_optional_authentication(**options)
      allow_unauthenticated_access(**options)
      before_action :resume_session, **options
    end
  end

  private
    def authenticated?
      Current.session.present?
    end

    def require_authentication
      resume_session || request_authentication
    end

    def resume_session
      Current.session ||= find_session_by_cookie
    end

    def find_session_by_cookie
      token = cookies[session_cookie]
      session = Session.find_active_by_token(token)
      delete_session_cookie if session.nil? && !token.to_s.empty?
      session
    end

    def request_authentication
      render_error :unauthorized, :unauthenticated
    end

    def start_new_session_for(user)
      Current.session = user.sessions.create!(user_agent: request.user_agent)
      cookies[session_cookie] = {
        value: Current.session.token,
        expires: Current.session.expires_at,
        httponly: true,
        same_site: :lax,
        secure: secure_session_cookie?
      }
    end

    def terminate_session
      Current.session.destroy!
      delete_session_cookie
    end

    def delete_session_cookie
      cookies.delete(session_cookie, secure: secure_session_cookie?)
    end

    def session_cookie
      Rails.configuration.x.session_cookie
    end

    def secure_session_cookie?
      session_cookie.start_with?("__Host-")
    end
end
