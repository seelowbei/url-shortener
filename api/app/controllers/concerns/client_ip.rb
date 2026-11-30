require "resolv"

module ClientIp
  private
    def client_ip
      forwarded_ip = request.headers["X-Client-Ip"].to_s

      from_web_proxy? && forwarded_ip.match?(Resolv::AddressRegex) ? forwarded_ip : request.remote_ip
    end

    def from_web_proxy?
      token = Rails.configuration.x.api_proxy_token
      return false if token.blank?

      ActiveSupport::SecurityUtils.secure_compare(request.headers["X-Proxy-Token"].to_s, token)
    end
end
