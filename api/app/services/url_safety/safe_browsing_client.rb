module UrlSafety
  class SafeBrowsingClient
    ENDPOINT = "https://safebrowsing.googleapis.com/v4/threatMatches:find"
    THREAT_TYPES = %w[MALWARE SOCIAL_ENGINEERING UNWANTED_SOFTWARE POTENTIALLY_HARMFUL_APPLICATION].freeze
    MAX_URLS = 500
    OPEN_TIMEOUT = 1
    READ_TIMEOUT = 2
    CLIENT_ID = "cellow-url-shortener"

    def initialize(api_key: Rails.configuration.x.safe_browsing_api_key)
      @api_key = api_key
    end

    def threats(urls)
      raise ArgumentError, "at most #{MAX_URLS} URLs per lookup" if urls.size > MAX_URLS
      return {} if urls.empty?
      raise Unavailable, "SAFE_BROWSING_API_KEY is not set" if api_key.blank?

      response = connection.post { |request| request.body = request_body(urls).to_json }
      JSON.parse(response.body).fetch("matches", []).to_h { |match| [ match.dig("threat", "url"), match["threatType"] ] }
    # The message only names the class: Faraday's messages can include the request URL and its key.
    rescue Faraday::Error, JSON::ParserError => error
      raise Unavailable, "Safe Browsing lookup failed (#{error.class})"
    end

    private
      attr_reader :api_key

      def connection
        Faraday.new(
          url: ENDPOINT, params: { key: api_key }, headers: { "Content-Type" => "application/json" },
          request: { open_timeout: OPEN_TIMEOUT, read_timeout: READ_TIMEOUT }
        ) do |faraday|
          faraday.response :raise_error
        end
      end

      def request_body(urls)
        {
          client: { clientId: CLIENT_ID, clientVersion: Rails.configuration.x.app_version },
          threatInfo: {
            threatTypes: THREAT_TYPES,
            platformTypes: %w[ANY_PLATFORM],
            threatEntryTypes: %w[URL],
            threatEntries: urls.map { |url| { url: } }
          }
        }
      end
  end
end
