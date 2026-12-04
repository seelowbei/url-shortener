require "rails_helper"

RSpec.describe Analytics::PosthogAdapter do
  subject(:adapter) { described_class.new(api_key: "phc_test", host: "https://posthog.test") }

  let(:timestamp) { Time.utc(2026, 12, 4, 10, 30) }
  let(:capture) do
    adapter.capture(event: "link_clicked", distinct_id: "visitor", timestamp:, properties: { link_id: 1 })
  end

  describe "#capture" do
    context "when PostHog accepts the event" do
      let!(:batch) { stub_request(:post, "https://posthog.test/batch/").to_return(status: 200, body: "{}") }

      it "sends the event once, with the click time" do
        capture

        expect(batch.with { |request| sent_event(request) in { event: "link_clicked", distinct_id: "visitor", timestamp: "2026-12-04T10:30:00.000Z", properties: { link_id: 1 } } }).to have_been_made.once
      end

      it "sends the project API key" do
        capture

        expect(batch.with { |request| sent_body(request)[:api_key] == "phc_test" }).to have_been_made
      end
    end

    context "when PostHog rejects the event" do
      before { stub_request(:post, "https://posthog.test/batch/").to_return(status: 503) }

      it "raises without retrying in place" do
        expect { capture }.to raise_error(Analytics::CaptureFailed)
        expect(a_request(:post, "https://posthog.test/batch/")).to have_been_made.once
      end
    end

    context "when PostHog is unreachable" do
      before { stub_request(:post, "https://posthog.test/batch/").to_timeout }

      it "raises" do
        expect { capture }.to raise_error(Analytics::CaptureFailed)
      end
    end
  end

  describe ".new" do
    it "refuses a blank API key" do
      expect { described_class.new(api_key: nil, host: "https://posthog.test") }.to raise_error(ArgumentError, /POSTHOG_PROJECT_API_KEY/)
    end
  end

  def sent_body(request)
    body = request.headers["Content-Encoding"] == "gzip" ? ActiveSupport::Gzip.decompress(request.body) : request.body
    JSON.parse(body, symbolize_names: true)
  end

  def sent_event(request)
    sent_body(request)[:batch].sole
  end
end
