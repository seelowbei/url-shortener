module Analytics
  class CaptureFailed < StandardError; end
  class Unavailable < StandardError; end

  RANGES = { "7d" => 7, "30d" => 30, "90d" => 90 }.freeze
  STATS_CACHE_TTL = 60.seconds

  def self.adapter
    @adapter ||= build_adapter
  end

  def self.link_stats(link, range:)
    Rails.cache.fetch([ "stats", link.id, range ], expires_in: STATS_CACHE_TTL) do
      adapter.link_stats(link, range)
    end
  end

  def self.build_adapter
    config = Rails.configuration.x

    case config.analytics_adapter
    when "posthog"
      PosthogAdapter.new(
        api_key: config.posthog_project_api_key, host: config.posthog_host,
        personal_api_key: config.posthog_personal_api_key, project_id: config.posthog_project_id,
        query_host: config.posthog_query_host, environment: config.app_env
      )
    when "fake" then FakeAdapter.new
    else raise ArgumentError, "Unknown ANALYTICS_ADAPTER: #{config.analytics_adapter.inspect}"
    end
  end
end
