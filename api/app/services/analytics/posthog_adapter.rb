module Analytics
  class PosthogAdapter < Adapter
    QUERY_OPEN_TIMEOUT = 2
    QUERY_READ_TIMEOUT = 5

    def initialize(api_key:, host:, secret_api_key:, project_id:, query_host:, environment:)
      raise ArgumentError, "POSTHOG_PROJECT_API_KEY is not set" if api_key.blank?
      raise ArgumentError, "POSTHOG_SECRET_API_KEY is not set" if secret_api_key.blank?
      raise ArgumentError, "POSTHOG_PROJECT_ID is not set" if project_id.blank?

      @client = PostHog::Client.new(api_key:, host:, sync_mode: true, max_retries: 0)
      @secret_api_key = secret_api_key
      @project_id = project_id
      @query_host = query_host
      @environment = environment
    end

    def capture(event:, distinct_id:, timestamp:, properties:)
      sent = client.capture(event:, distinct_id:, timestamp:, properties:)
      raise CaptureFailed, "PostHog did not accept the #{event} event" unless sent
    end

    def link_stats(link, range)
      query = StatsQuery.new(link_id: link.id, range:, environment:)
      threads = query.requests.transform_values { |request| Thread.new { run_endpoint(**request) } }
      query.map(threads.transform_values(&:value))
    rescue Faraday::Error, KeyError => error
      raise Unavailable, "PostHog query failed: #{error.class}"
    end

    private
      attr_reader :client, :secret_api_key, :project_id, :query_host, :environment

      def run_endpoint(endpoint:, variables:)
        Thread.current.report_on_exception = false
        path = "api/environments/#{project_id}/endpoints/#{endpoint}/run"
        results = connection.post(path, { variables: }).body.fetch("results")
        raise Unavailable, "PostHog endpoint #{endpoint} returned no rows" unless results.is_a?(Array)

        results
      end

      def connection
        Faraday.new(
          url: query_host,
          headers: { "Authorization" => "Bearer #{secret_api_key}" },
          request: { open_timeout: QUERY_OPEN_TIMEOUT, read_timeout: QUERY_READ_TIMEOUT }
        ) do |faraday|
          faraday.request :json
          faraday.response :raise_error
          faraday.response :json, content_type: //
        end
      end
  end
end
