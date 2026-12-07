require "rails_helper"
require "support/safe_browsing"

RSpec.describe UrlSafety::SafeBrowsingClient do
  include SafeBrowsingHelpers

  subject(:client) { described_class.new(api_key: "test-key") }

  let(:urls) { [ "https://bad.example/", "https://good.example/" ] }

  describe "#threats" do
    it "returns the threat type of each matching URL" do
      stub_safe_browsing("https://bad.example/" => "MALWARE")

      expect(client.threats(urls)).to eq("https://bad.example/" => "MALWARE")
    end

    it "returns an empty hash when nothing matches" do
      stub_safe_browsing

      expect(client.threats(urls)).to eq({})
    end

    it "sends every URL, the four threat types and the key in one request" do
      stub_safe_browsing

      client.threats(urls)

      expect(
        a_request(:post, "https://safebrowsing.googleapis.com/v4/threatMatches:find?key=test-key").with do |request|
          info = JSON.parse(request.body)["threatInfo"]
          info["threatEntries"] == urls.map { |url| { "url" => url } } &&
            info["threatTypes"] == %w[MALWARE SOCIAL_ENGINEERING UNWANTED_SOFTWARE POTENTIALLY_HARMFUL_APPLICATION] &&
            info["platformTypes"] == %w[ANY_PLATFORM] && info["threatEntryTypes"] == %w[URL]
        end
      ).to have_been_made.once
    end

    it "makes no request for an empty list" do
      expect(client.threats([])).to eq({})
    end

    it "refuses more than 500 URLs" do
      expect { client.threats(Array.new(501) { |n| "https://example.com/#{n}" }) }.to raise_error(ArgumentError)
    end

    it "sets a 1 s open and 2 s read timeout" do
      connection = client.send(:connection)

      expect(connection.options.to_h.slice(:open_timeout, :read_timeout)).to eq(open_timeout: 1, read_timeout: 2)
    end

    it "raises Unavailable on a timeout" do
      stub_safe_browsing_timeout

      expect { client.threats(urls) }.to raise_error(UrlSafety::Unavailable)
    end

    it "raises Unavailable on an error status without the key in the message" do
      stub_request(:post, SafeBrowsingHelpers::SAFE_BROWSING_URL).to_return(status: 503)

      expect { client.threats(urls) }.to raise_error(UrlSafety::Unavailable) { |error| expect(error.message).not_to include("test-key") }
    end

    it "raises Unavailable on a malformed body" do
      stub_request(:post, SafeBrowsingHelpers::SAFE_BROWSING_URL).to_return(status: 200, body: "<html>")

      expect { client.threats(urls) }.to raise_error(UrlSafety::Unavailable)
    end

    it "raises Unavailable without a key" do
      expect { described_class.new(api_key: nil).threats(urls) }.to raise_error(UrlSafety::Unavailable)
    end
  end
end
