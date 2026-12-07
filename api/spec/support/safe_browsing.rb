module SafeBrowsingHelpers
  SAFE_BROWSING_URL = %r{\Ahttps://safebrowsing\.googleapis\.com/v4/threatMatches:find}

  def stub_safe_browsing(matches = {})
    body = matches.empty? ? {} : { matches: matches.map { |url, threat| safe_browsing_match(url, threat) } }
    stub_request(:post, SAFE_BROWSING_URL).to_return(status: 200, body: body.to_json, headers: { "Content-Type" => "application/json" })
  end

  def stub_safe_browsing_timeout
    stub_request(:post, SAFE_BROWSING_URL).to_timeout
  end

  def with_safe_browsing_key(key = "test-key")
    original = Rails.configuration.x.safe_browsing_api_key
    Rails.configuration.x.safe_browsing_api_key = key
    yield
  ensure
    Rails.configuration.x.safe_browsing_api_key = original
  end

  private
    def safe_browsing_match(url, threat)
      {
        threatType: threat, platformType: "ANY_PLATFORM", threatEntryType: "URL",
        threat: { url: }, cacheDuration: "300s"
      }
    end
end
