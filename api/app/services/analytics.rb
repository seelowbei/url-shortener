module Analytics
  class CaptureFailed < StandardError; end

  def self.adapter
    @adapter ||= build_adapter
  end

  def self.build_adapter
    config = Rails.configuration.x

    case config.analytics_adapter
    when "posthog" then PosthogAdapter.new(api_key: config.posthog_project_api_key, host: config.posthog_host)
    when "fake" then FakeAdapter.new
    else raise ArgumentError, "Unknown ANALYTICS_ADAPTER: #{config.analytics_adapter.inspect}"
    end
  end
end
