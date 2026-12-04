require "rails_helper"

RSpec.describe Analytics do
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
      allow(Rails.configuration.x).to receive(:posthog_project_api_key).and_return("phc_test")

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
end
