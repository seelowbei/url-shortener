require "rails_helper"

RSpec.describe Analytics do
  include ActiveSupport::Testing::TimeHelpers

  describe ".build_adapter" do
    around do |example|
      config = Rails.configuration.x
      original = config.analytics_adapter
      example.run
    ensure
      config.analytics_adapter = original
    end

    it "builds the fake adapter" do
      Rails.configuration.x.analytics_adapter = "fake"

      expect(described_class.build_adapter).to be_a(Analytics::FakeAdapter)
    end

    it "builds the PostHog adapter" do
      Rails.configuration.x.analytics_adapter = "posthog"
      allow(Rails.configuration.x).to receive_messages(
        posthog_project_api_key: "phc_test", posthog_personal_api_key: "phx_test", posthog_project_id: "123"
      )

      expect(described_class.build_adapter).to be_a(Analytics::PosthogAdapter)
    end

    it "refuses an unknown adapter" do
      Rails.configuration.x.analytics_adapter = "mixpanel"

      expect { described_class.build_adapter }.to raise_error(ArgumentError, /mixpanel/)
    end
  end

  describe ".adapter" do
    it "uses the fake adapter in tests" do
      expect(described_class.adapter).to be_a(Analytics::FakeAdapter)
    end
  end

  describe ".link_stats" do
    let(:link) { create(:link) }
    let(:cache) { ActiveSupport::Cache::MemoryStore.new }

    before do
      allow(Rails).to receive(:cache).and_return(cache)
      allow(described_class.adapter).to receive(:link_stats).and_call_original
    end

    it "caches the adapter's stats per link and range for 60 seconds" do
      2.times { described_class.link_stats(link, range: "7d") }
      described_class.link_stats(link, range: "30d")

      expect(described_class.adapter).to have_received(:link_stats).with(link, "7d").once
      expect(described_class.adapter).to have_received(:link_stats).with(link, "30d").once
    end

    it "asks again once the cache expires" do
      described_class.link_stats(link, range: "7d")

      travel_to(61.seconds.from_now) { described_class.link_stats(link, range: "7d") }

      expect(described_class.adapter).to have_received(:link_stats).twice
    end
  end
end
