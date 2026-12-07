require "rails_helper"
require "support/posthog_query"

RSpec.describe Analytics::PosthogAdapter do
  include PosthogQuery

  subject(:adapter) { posthog_adapter }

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

  describe "#link_stats" do
    let(:link) { create(:link) }

    it "runs the five queries with the personal API key" do
      query = stub_posthog_query

      adapter.link_stats(link, "7d")

      expect(query.with(headers: { "Authorization" => "Bearer phx_test" })).to have_been_made.times(5)
      %w[totals timeseries referrers countries devices].each do |name|
        expect(a_request(:post, PosthogQuery::QUERY_URL).with { |request| sent_query(request)["name"] == "link_stats_#{name}" }).to have_been_made.once
      end
    end

    it "passes the link, environment and range as values" do
      stub_posthog_query

      adapter.link_stats(link, "7d")

      expect(a_request(:post, PosthogQuery::QUERY_URL).with { |request|
        body = sent_query(request)
        body.dig("query", "kind") == "HogQLQuery" &&
          body.dig("query", "values") == { "link_id" => link.id.to_s, "environment" => "test", "days_before" => 6 }
      }).to have_been_made.times(5)
    end

    it "returns the mapped stats" do
      stub_posthog_query(totals: [ [ 3, 2 ] ])

      expect(adapter.link_stats(link, "7d")).to have_attributes(range: "7d", total_clicks: 3, unique_visitors: 2)
    end

    it "uses a 2 second open timeout and a 5 second read timeout" do
      options = adapter.send(:connection).options

      expect([ options.open_timeout, options.read_timeout ]).to eq([ 2, 5 ])
    end

    {
      "an error status" => ->(stub) { stub.to_return(status: 429) },
      "a timeout" => ->(stub) { stub.to_timeout },
      "a refused connection" => ->(stub) { stub.to_raise(Errno::ECONNREFUSED) },
      "a body that isn't JSON" => ->(stub) { stub.to_return(status: 200, body: "<html>") },
      "a body without results" => ->(stub) { stub.to_return(status: 200, body: { query_status: { complete: false } }.to_json) }
    }.each do |failure, respond|
      it "raises Unavailable on #{failure}, without retrying" do
        respond.call(stub_request(:post, PosthogQuery::QUERY_URL))

        expect { adapter.link_stats(link, "7d") }.to raise_error(Analytics::Unavailable)
        expect(a_request(:post, PosthogQuery::QUERY_URL)).to have_been_made.times(5)
      end
    end
  end

  describe ".new" do
    let(:options) do
      {
        api_key: "phc_test", host: "https://posthog.test", personal_api_key: "phx_test", project_id: "123",
        query_host: "https://posthog.test", environment: "test"
      }
    end

    it "refuses a blank API key" do
      expect { described_class.new(**options, api_key: nil) }.to raise_error(ArgumentError, /POSTHOG_PROJECT_API_KEY/)
    end

    it "refuses a blank personal API key" do
      expect { described_class.new(**options, personal_api_key: "") }.to raise_error(ArgumentError, /POSTHOG_PERSONAL_API_KEY/)
    end

    it "refuses a blank project ID" do
      expect { described_class.new(**options, project_id: nil) }.to raise_error(ArgumentError, /POSTHOG_PROJECT_ID/)
    end
  end

  def sent_query(request)
    JSON.parse(request.body)
  end

  def sent_body(request)
    body = request.headers["Content-Encoding"] == "gzip" ? ActiveSupport::Gzip.decompress(request.body) : request.body
    JSON.parse(body, symbolize_names: true)
  end

  def sent_event(request)
    sent_body(request)[:batch].sole
  end
end
