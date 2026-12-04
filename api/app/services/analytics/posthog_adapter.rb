module Analytics
  class PosthogAdapter < Adapter
    def initialize(api_key:, host:)
      raise ArgumentError, "POSTHOG_PROJECT_API_KEY is not set" if api_key.blank?

      @client = PostHog::Client.new(api_key:, host:, sync_mode: true, max_retries: 0)
    end

    def capture(event:, distinct_id:, timestamp:, properties:)
      sent = client.capture(event:, distinct_id:, timestamp:, properties:)
      raise CaptureFailed, "PostHog did not accept the #{event} event" unless sent
    end

    private
      attr_reader :client
  end
end
