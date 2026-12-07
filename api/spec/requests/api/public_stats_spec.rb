require "swagger_helper"
require "support/posthog_query"

RSpec.describe "Public stats API", type: :request do
  include PosthogQuery

  path "/api/public/links/{code}/stats" do
    parameter name: :code, in: :path, required: true, schema: { type: :string }, description: "Case-sensitive"

    get "Public link analytics" do
      tags "Public"
      operationId "getPublicLinkStats"
      description "The link's analytics for anyone, with no session, while its public stats are on. A deleted, " \
        "disabled or flagged link, one with public stats off and an unknown code all get the same 404. " \
        "Shares the owner endpoint's 60-second cache per link and range."
      produces "application/json"
      parameter name: :range, in: :query, required: false, schema: { type: :string, enum: %w[7d 30d 90d] },
        description: "Defaults to 30d"

      let(:code) { create(:link, code: "my-docs", destination_url: "https://docs.example.com/a/b?c=d").code }
      let(:range) { "7d" }

      response "200", "the link's public analytics" do
        schema "$ref" => "#/components/schemas/PublicLinkStats"

        run_test! "returns the link summary and stats for the range" do
          expect(response.parsed_body["link"]).to include(
            "code" => "my-docs", "short_url" => end_with("/my-docs"), "destination_domain" => "docs.example.com"
          )
          expect(response.parsed_body.dig("stats", "timeseries").size).to eq(7)
        end
      end

      response "400", "range is not 7d, 30d or 90d (bad_request)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:range) { "1y" }

        run_test! "returns bad_request" do
          expect(response.parsed_body.dig("error", "code")).to eq("bad_request")
        end
      end

      response "404", "unknown, deleted, disabled, flagged or public stats off (not_found)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:code) { create(:link, stats_public: false).code }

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

  describe "GET /api/public/links/:code/stats" do
    let!(:link) { create(:link, user: create(:user), code: "my-docs") }

    it "defaults to 30 days" do
      get_stats

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig("stats", "range")).to eq("30d")
    end

    it "never exposes the full destination URL or the owner" do
      get_stats

      expect(response.parsed_body["link"].keys).to contain_exactly("code", "short_url", "destination_domain", "created_at")
    end

    it "shows an anonymous link" do
      create(:link, user: nil, code: "anon-link")

      get "/api/public/links/anon-link/stats"

      expect(response).to have_http_status(:ok)
    end

    it "matches the code case-sensitively" do
      get "/api/public/links/MY-DOCS/stats"

      expect(response).to have_http_status(:not_found)
    end

    it "ignores a session cookie" do
      cookies[Rails.configuration.x.session_cookie] = "not-a-session"

      get_stats

      expect(response).to have_http_status(:ok)
      expect(response.headers).not_to include("Set-Cookie")
    end

    {
      "deleted" => { deleted_at: Time.current },
      "disabled" => { disabled_at: Time.current },
      "flagged" => { scan_status: "flagged", flagged_at: Time.current },
      "private" => { stats_public: false }
    }.each do |state, attributes|
      it "hides a #{state} link without asking PostHog" do
        allow(Analytics).to receive(:link_stats)
        link.update_columns(attributes)

        get_stats

        expect(response).to have_http_status(:not_found)
        expect(Analytics).not_to have_received(:link_stats)
      end
    end

    it "shares the owner endpoint's cache" do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      allow(Analytics).to receive(:adapter).and_return(posthog_adapter)
      query = stub_posthog_query

      2.times { get_stats }

      expect(query).to have_been_made.times(5)
      expect(Rails.cache.read([ "stats", link.id, "30d" ])).to be_present
    end

    def get_stats(params = {})
      get "/api/public/links/my-docs/stats", params:
    end
  end
end
