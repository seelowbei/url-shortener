require "rails_helper"

RSpec.describe Visitor do
  let(:iphone) { "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1" }
  let(:ipad) { "Mozilla/5.0 (iPad; CPU OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1" }
  let(:mac_chrome) { "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36" }
  let(:day) { Date.new(2026, 12, 4) }

  describe "#id" do
    let(:visitor) { described_class.new(ip: "203.0.113.7", user_agent: iphone) }

    it "is a SHA256 hex digest" do
      expect(visitor.id(on: day)).to match(/\A\h{64}\z/)
    end

    it "is stable within a day" do
      expect(visitor.id(on: day)).to eq(described_class.new(ip: "203.0.113.7", user_agent: iphone).id(on: day))
    end

    it "changes the next day" do
      expect(visitor.id(on: day)).not_to eq(visitor.id(on: day + 1))
    end

    it "differs by IP" do
      expect(visitor.id(on: day)).not_to eq(described_class.new(ip: "203.0.113.8", user_agent: iphone).id(on: day))
    end

    it "differs by user agent" do
      expect(visitor.id(on: day)).not_to eq(described_class.new(ip: "203.0.113.7", user_agent: ipad).id(on: day))
    end

    it "is not a plain hash of the IP and user agent" do
      expect(visitor.id(on: day)).not_to eq(Digest::SHA256.hexdigest("203.0.113.7#{iphone}"))
    end
  end

  describe "#bot?" do
    [
      "Slackbot-LinkExpanding 1.0 (+https://api.slack.com/robots)",
      "Twitterbot/1.0",
      "facebookexternalhit/1.1 (+http://www.facebook.com/externalhit_uatext.php)",
      "Mozilla/5.0 (compatible; Discordbot/2.0; +https://discordapp.com)",
      "LinkedInBot/1.0 (compatible; Mozilla/5.0; Apache-HttpClient +http://www.linkedin.com)",
      "WhatsApp/2.23.20.0",
      "curl/8.7.1",
      "Wget/1.21.4",
      "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)",
      ""
    ].each do |user_agent|
      it "is true for #{user_agent.inspect}" do
        expect(described_class.new(ip: "203.0.113.7", user_agent:)).to be_bot
      end
    end

    it "is true without a user agent" do
      expect(described_class.new(ip: "203.0.113.7", user_agent: nil)).to be_bot
    end

    it "is false for a browser" do
      expect(described_class.new(ip: "203.0.113.7", user_agent: mac_chrome)).not_to be_bot
    end
  end

  describe "#properties" do
    {
      iphone: { "$browser": "Safari", "$os": "iOS", "$device_type": "Mobile" },
      ipad: { "$browser": "Safari", "$os": "iOS", "$device_type": "Tablet" },
      mac_chrome: { "$browser": "Chrome", "$os": "macOS", "$device_type": "Desktop" }
    }.each do |name, properties|
      it "parses #{name}" do
        expect(described_class.new(ip: "203.0.113.7", user_agent: public_send(name)).properties).to eq(properties)
      end
    end
  end
end
