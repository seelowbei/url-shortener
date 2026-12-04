class Visitor
  def initialize(ip:, user_agent:)
    @ip = ip
    @user_agent = user_agent.to_s
  end

  def id(on:)
    Digest::SHA256.hexdigest("#{ip}#{user_agent}#{daily_salt(on)}")
  end

  def bot?
    Browser::Bot.new(user_agent).bot?
  end

  def properties
    { "$browser": browser.name, "$os": os, "$device_type": device_type }
  end

  private
    attr_reader :ip, :user_agent

    def daily_salt(date)
      Rails.application.key_generator.generate_key("visitor-salt/#{date.iso8601}").unpack1("H*")
    end

    def browser
      @browser ||= Browser.new(user_agent)
    end

    def os
      browser.platform.ios? ? "iOS" : browser.platform.name
    end

    def device_type
      if browser.device.tablet? then "Tablet"
      elsif browser.device.mobile? then "Mobile"
      else "Desktop"
      end
    end
end
