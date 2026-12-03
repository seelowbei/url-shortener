module SessionCookies
  def signed_session_cookie(session_id)
    jar = ActionDispatch::Request.new(Rails.application.env_config.dup).cookie_jar
    jar.signed[:session_id] = session_id
    CGI.escape(jar[:session_id])
  end

  def known_device_cookie(user, device_id: "device-1")
    jar = ActionDispatch::Request.new(Rails.application.env_config.dup).cookie_jar
    jar.encrypted[:device_id] = [ user.id, device_id ]
    jar[:device_id]
  end

  def device_cookie_line
    Array(response.headers["Set-Cookie"]).flat_map { |value| value.split("\n") }
      .find { |line| line.start_with?("device_id=") }
  end

  def sign_in_as(session)
    cookies[:session_id] = session.token
  end

  def session_cookie_line
    Array(response.headers["Set-Cookie"]).flat_map { |value| value.split("\n") }
      .find { |line| line.start_with?("session_id=") }
  end
end
