require "swagger_helper"
require "support/session_cookies"
require "support/posthog_query"

RSpec.describe "Stats API", type: :request do
  include SessionCookies
  include PosthogQuery

  path "/api/links/{code}/stats" do
    parameter name: :code, in: :path, required: true, schema: { type: :string }, description: "Case-sensitive"

    get "Link analytics" do
      tags "Links"
      operationId "getLinkStats"
      description "Clicks, unique visitors, a daily timeseries and the top referrers, countries, devices and browsers " \
        "over the range, for the link's owner only. Another user's, an anonymous, a deleted and an unknown code " \
        "all get the same 404. Results are cached for 60 seconds per link and range."
      produces "application/json"
      security [ session_cookie: [] ]
      parameter name: :range, in: :query, required: false, schema: { type: :string, enum: %w[7d 30d 90d] },
        description: "Defaults to 30d"

      let(:user_session) { create(:session) }
      let(:code) { create(:link, user: user_session.user, code: "my-docs").code }
      let(:range) { "7d" }
      let(:signed_in) { true }

      before { sign_in_as(user_session) if signed_in }

      response "200", "the link's analytics" do
        schema "$ref" => "#/components/schemas/LinkStats"

        run_test! "returns stats for the range" do
          expect(response.parsed_body["range"]).to eq("7d")
          expect(response.parsed_body["timeseries"].size).to eq(7)
        end
      end

      response "400", "range is not 7d, 30d or 90d (bad_request)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:range) { "1y" }

        run_test! "returns bad_request" do
          expect(response.parsed_body.dig("error", "code")).to eq("bad_request")
        end
      end

      response "401", "missing, invalid or expired session (unauthenticated)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:signed_in) { false }

        run_test! "returns unauthenticated" do
          expect(response.parsed_body.dig("error", "code")).to eq("unauthenticated")
        end
      end

      response "404", "not the user's link, deleted or unknown (not_found)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:code) { create(:link, user: create(:user)).code }

        run_test! "returns not_found" do
          expect(response.parsed_body.dig("error", "code")).to eq("not_found")
        end
      end

      response "503", "PostHog failed or timed out (analytics_unavailable)" do
        schema "$ref" => "#/components/schemas/Error"

        before do
          allow(Analytics).to receive(:adapter).and_return(posthog_adapter)
          stub_request(:post, PosthogQuery::ENDPOINT_URL).to_return(status: 502)
        end

        run_test! "returns analytics_unavailable" do
          expect(response.parsed_body.dig("error", "code")).to eq("analytics_unavailable")
        end
      end
    end
  end

  describe "GET /api/links/:code/stats" do
    let(:user_session) { create(:session) }
    let(:user) { user_session.user }
    let!(:link) { create(:link, user:, code: "my-docs") }

    before { sign_in_as(user_session) }

    it "defaults to 30 days" do
      get_stats

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["range"]).to eq("30d")
      expect(response.parsed_body["timeseries"].size).to eq(30)
    end

    it "accepts each range" do
      Analytics::RANGES.each do |range, days|
        get_stats(range:)

        expect(response.parsed_body["timeseries"].size).to eq(days)
      end
    end

    it "returns stats for disabled and flagged links" do
      link.update!(disabled_at: Time.current)

      get_stats

      expect(response).to have_http_status(:ok)
    end

    context "with a link the user cannot see" do
      it "hides another user's link" do
        create(:link, user: create(:user), code: "theirs")

        get "/api/links/theirs/stats"

        expect(response).to have_http_status(:not_found)
      end

      it "hides an anonymous link" do
        create(:link, user: nil, code: "anon-link")

        get "/api/links/anon-link/stats"

        expect(response).to have_http_status(:not_found)
      end

      it "hides a deleted link" do
        link.soft_delete!

        get_stats

        expect(response).to have_http_status(:not_found)
      end

      it "never asks PostHog" do
        allow(Analytics).to receive(:link_stats)
        create(:link, user: create(:user), code: "theirs")

        get "/api/links/theirs/stats"

        expect(Analytics).not_to have_received(:link_stats)
      end
    end

    context "with PostHog" do
      let(:adapter) { posthog_adapter }
      let(:rows) do
        {
          totals: [ [ 12, 9 ] ],
          timeseries: [ [ "#{Time.now.utc.to_date.iso8601}T00:00:00Z", 12 ] ],
          referrers: [ [ "t.co", 8 ], [ "$direct", 4 ] ],
          countries: [ [ "SG", 10 ], [ nil, 2 ] ],
          devices: [ [ "Mobile", "Safari", 7 ], [ "Desktop", "Chrome", 5 ] ]
        }
      end

      before { allow(Analytics).to receive(:adapter).and_return(adapter) }

      it "maps the query results" do
        stub_posthog_query(rows)

        get_stats

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body).to include(
          "range" => "30d",
          "total_clicks" => 12,
          "unique_visitors" => 9,
          "referrers" => [ { "domain" => "t.co", "clicks" => 8 }, { "domain" => "$direct", "clicks" => 4 } ],
          "countries" => [ { "code" => "SG", "clicks" => 10 }, { "code" => nil, "clicks" => 2 } ],
          "devices" => [ { "type" => "Mobile", "clicks" => 7 }, { "type" => "Desktop", "clicks" => 5 } ],
          "browsers" => [ { "name" => "Safari", "clicks" => 7 }, { "name" => "Chrome", "clicks" => 5 } ]
        )
        expect(response.parsed_body["timeseries"].last).to eq("date" => Time.now.utc.to_date.iso8601, "clicks" => 12)
      end

      it "caches the result for 60 seconds per link and range" do
        allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
        query = stub_posthog_query(rows)

        2.times { get_stats }
        get_stats(range: "7d")

        expect(query).to have_been_made.times(10)
        expect(Rails.cache.read([ "stats", link.id, "30d" ]).total_clicks).to eq(12)
      end

      it "does not cache a failure" do
        allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
        stub_request(:post, PosthogQuery::ENDPOINT_URL).to_return(status: 500)

        get_stats
        expect(response).to have_http_status(:service_unavailable)

        stub_posthog_query(rows)
        get_stats
        expect(response).to have_http_status(:ok)
      end

      it "returns 503 when PostHog answers with an error" do
        stub_request(:post, PosthogQuery::ENDPOINT_URL).to_return(status: 500)

        get_stats

        expect(response).to have_http_status(:service_unavailable)
        expect(response.parsed_body["error"]).to include("code" => "analytics_unavailable", "fields" => nil)
      end

      it "returns 503 when PostHog times out" do
        stub_request(:post, PosthogQuery::ENDPOINT_URL).to_timeout

        get_stats

        expect(response).to have_http_status(:service_unavailable)
        expect(response.parsed_body.dig("error", "code")).to eq("analytics_unavailable")
      end

      it "returns 503 when PostHog is unreachable" do
        stub_request(:post, PosthogQuery::ENDPOINT_URL).to_raise(Errno::ECONNREFUSED)

        get_stats

        expect(response).to have_http_status(:service_unavailable)
      end

      it "reports the failure to Sentry without the request details" do
        allow(Sentry).to receive(:capture_exception)
        stub_request(:post, PosthogQuery::ENDPOINT_URL).to_timeout

        get_stats

        expect(Sentry).to have_received(:capture_exception).with(an_instance_of(Analytics::Unavailable))
      end
    end

    def get_stats(params = {})
      get "/api/links/my-docs/stats", params:
    end
  end
end
