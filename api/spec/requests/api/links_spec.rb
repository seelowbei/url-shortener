require "swagger_helper"
require "support/session_cookies"

RSpec.describe "Links API", type: :request do
  include ActiveSupport::Testing::TimeHelpers
  include SessionCookies

  path "/api/links" do
    post "Shorten a URL" do
      tags "Links"
      operationId "createLink"
      description "Open to anonymous users; a logged-in user's link belongs to their account. " \
        "Rate limited to 10 creates a minute per client when anonymous and 60 per user when logged in. " \
        "An invalid or expired session cookie is treated as anonymous. " \
        "State-changing requests must send an allowed Origin header."
      consumes "application/json"
      produces "application/json"
      security [ {}, { session_cookie: [] } ]
      parameter name: :Origin, in: :header, required: false, schema: { type: :string },
        description: "Set by the browser; must be in ALLOWED_ORIGINS, or the request gets 403"
      parameter name: :body, in: :body, required: true, schema: { "$ref" => "#/components/schemas/LinkCreate" }

      let(:Origin) { "http://localhost:3001" }
      let(:body) { { link: { url: "https://example.com/page" } } }

      response "201", "link created" do
        schema "$ref" => "#/components/schemas/Link"

        run_test! "returns the link" do
          link = Link.sole

          expect(response.parsed_body).to eq(
            "code" => link.code,
            "short_url" => "http://localhost:3000/#{link.code}",
            "destination_url" => "https://example.com/page",
            "custom_alias" => false,
            "clicks_count" => 0,
            "stats_public" => true,
            "status" => "active",
            "created_at" => link.created_at.as_json
          )
        end
      end

      response "422", "invalid URL or alias (validation_failed), or alias taken (alias_taken)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:body) { { link: { url: "ftp://example.com", alias: "admin" } } }

        run_test! "returns the errors by field" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "validation_failed",
            "message" => "Validation failed",
            "fields" => {
              "url" => [ "must be an http or https URL with a host" ],
              "alias" => [ "is reserved" ]
            }
          )
        end
      end

      response "400", "missing link parameter" do
        schema "$ref" => "#/components/schemas/Error"

        let(:body) { { url: "https://example.com/page" } }

        run_test! "names the parameter" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "bad_request", "message" => "Missing or invalid parameter: link", "fields" => nil
          )
        end
      end

      response "403", "Origin not allowed" do
        schema "$ref" => "#/components/schemas/Error"

        let(:Origin) { "https://evil.example" }

        run_test! "returns invalid_origin" do
          expect(response.parsed_body.dig("error", "code")).to eq("invalid_origin")
        end
      end

      response "429", "rate limited" do
        schema "$ref" => "#/components/schemas/Error"

        before { allow(Rails.cache).to receive(:increment).and_return(11) }

        run_test! "returns rate_limited" do
          expect(response.parsed_body.dig("error", "code")).to eq("rate_limited")
        end
      end
    end
  end

  describe "POST /api/links" do
    subject(:create_link) { post "/api/links", params:, headers:, as: :json }

    let(:params) { { link: { url: "https://example.com/page" } } }
    let(:headers) { { "Origin" => "http://localhost:3001" } }

    let(:user_session) { create(:session) }
    let(:queries) { [] }

    def record_queries(&)
      subscriber = ->(event) { queries << event.payload[:sql] }
      ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record", &)
    end

    it "creates an anonymous link" do
      expect { create_link }.to change(Link, :count).by(1)
      expect(Link.sole.user_id).to be_nil
    end

    it "doesn't look up a session without a cookie" do
      record_queries { create_link }

      expect(response).to have_http_status(:created)
      expect(queries.grep(/"sessions"|"users"/)).to be_empty
    end

    context "when logged in" do
      before { sign_in_as(user_session) }

      it "creates a link owned by the user" do
        create_link

        expect(response).to have_http_status(:created)
        expect(Link.sole.user).to eq(user_session.user)
      end

      context "with an alias" do
        let(:params) { { link: { url: "https://example.com/page", alias: "my-docs" } } }

        it "creates the aliased link owned by the user" do
          create_link

          expect(Link.sole).to have_attributes(code: "my-docs", user: user_session.user)
        end
      end

      it "returns the same body as for an anonymous link" do
        create_link

        expect(response.parsed_body.keys).to contain_exactly(
          "code", "short_url", "destination_url", "custom_alias", "clicks_count", "stats_public", "status", "created_at"
        )
      end
    end

    context "with an expired session cookie" do
      before do
        travel_to(Time.utc(2026, 1, 1)) { sign_in_as(user_session) }
      end

      it "creates an anonymous link" do
        travel_to(Time.utc(2026, 1, 1) + 30.days) { create_link }

        expect(response).to have_http_status(:created)
        expect(Link.sole.user_id).to be_nil
      end
    end

    context "with a tampered session cookie" do
      let(:headers) { super().merge("Cookie" => "session_id=#{user_session.token.succ}") }

      it "creates an anonymous link" do
        create_link

        expect(response).to have_http_status(:created)
        expect(Link.sole.user_id).to be_nil
      end
    end

    context "with a session cookie that isn't a token" do
      let(:headers) { super().merge("Cookie" => "session_id=#{user_session.id}") }

      it "creates an anonymous link" do
        create_link

        expect(response).to have_http_status(:created)
        expect(Link.sole.user_id).to be_nil
      end
    end

    context "with an alias" do
      let(:params) { { link: { url: "https://example.com/page", alias: "my-docs" } } }

      it "creates the link under the alias" do
        create_link

        expect(response).to have_http_status(:created)
        expect(Link.sole).to have_attributes(code: "my-docs", custom_alias: true)
      end

      context "when the alias is taken" do
        before { create(:link, code: "my-docs") }

        it "responds with 422 alias_taken" do
          create_link

          expect(response).to have_http_status(:unprocessable_content)
          expect(response.parsed_body["error"]).to eq(
            "code" => "alias_taken",
            "message" => "Alias is already taken",
            "fields" => { "alias" => [ "is already taken" ] }
          )
        end
      end

      context "when the alias is taken in another case" do
        before { create(:link, code: "My-Docs") }

        it "creates the link" do
          create_link

          expect(response).to have_http_status(:created)
          expect(response.parsed_body["code"]).to eq("my-docs")
        end
      end
    end

    context "when the link is invalid" do
      let(:params) { { link: { url: "ftp://example.com" } } }

      it "creates nothing" do
        expect { create_link }.not_to change(Link, :count)
      end
    end

    context "when the URL has non-ASCII characters" do
      let(:params) { { link: { url: "https://a.com/é" } } }

      before { create_link }

      it "returns the encoded URL" do
        expect(response).to have_http_status(:created)
        expect(response.parsed_body["destination_url"]).to eq("https://a.com/%C3%A9")
      end

      it "redirects to the encoded URL" do
        get "/#{response.parsed_body["code"]}"

        expect(response).to redirect_to("https://a.com/%C3%A9")
      end
    end

    context "when the URL contains a username" do
      let(:params) { { link: { url: "http://localhost@evil.example/" } } }

      it "responds with 422" do
        create_link

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body["error"]).to eq(
          "code" => "validation_failed",
          "message" => "Validation failed",
          "fields" => { "url" => [ "can't contain a username or password" ] }
        )
      end
    end

    context "when the URL is missing" do
      let(:params) { { link: { alias: "my-docs" } } }

      it "responds with 422" do
        create_link

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.dig("error", "fields")).to eq("url" => [ "can't be blank" ])
      end
    end

    context "when the Origin is not allowed" do
      let(:headers) { { "Origin" => "https://evil.example" } }

      it "creates nothing" do
        expect { create_link }.not_to change(Link, :count)
      end
    end

    context "when the body is malformed JSON" do
      subject(:create_link) do
        post "/api/links", params: "{", headers: headers.merge("Content-Type" => "application/json")
      end

      it "responds with 400" do
        create_link

        expect(response).to have_http_status(:bad_request)
        expect(response.parsed_body["error"]).to eq(
          "code" => "bad_request", "message" => "Malformed request body", "fields" => nil
        )
      end
    end

    describe "rate limit" do
      let(:store) { ActiveSupport::Cache::MemoryStore.new }
      let(:ip) { "203.0.113.7" }
      let(:rate_limit_keys) { [] }

      def post_link(from: ip)
        post "/api/links", params:, headers: headers.merge("REMOTE_ADDR" => from), as: :json
      end

      before do
        allow(Rails.cache).to receive(:increment) do |key, *args, **options|
          rate_limit_keys << key
          store.increment(key, *args, **options)
        end
      end

      context "when anonymous" do
        before { 10.times { post_link } }

        it "allows 10 requests" do
          expect(response).to have_http_status(:created)
        end

        it "rejects the 11th request" do
          expect { post_link }.not_to change(Link, :count)
          expect(response).to have_http_status(:too_many_requests)
        end

        it "counts requests per minute" do
          expect(Rails.cache).to have_received(:increment).with(anything, 1, expires_in: 1.minute).exactly(10).times
        end

        it "counts other clients separately" do
          post_link(from: "203.0.113.8")

          expect(response).to have_http_status(:created)
        end

        it "uses the same key for the same IP" do
          expect(rate_limit_keys.uniq.size).to eq(1)
        end

        it "uses a SHA256-sized digest in the key" do
          expect(rate_limit_keys).to all(match(%r{\Arate-limit:api/links:\h{64}\z}))
        end

        it "doesn't expose the IP in the key" do
          expect(rate_limit_keys.first).not_to include(ip)
        end

        it "doesn't use an unkeyed hash of the IP" do
          expect(rate_limit_keys.first).not_to include(Digest::SHA256.hexdigest(ip))
        end

        it "doesn't limit a logged-in user from the same IP" do
          sign_in_as(user_session)
          post_link

          expect(response).to have_http_status(:created)
          expect(Link.last.user).to eq(user_session.user)
        end

        it "treats an expired session as anonymous" do
          sign_in_as(travel_to(Session::LIFETIME.ago) { create(:session) })
          post_link

          expect(response).to have_http_status(:too_many_requests)
        end
      end

      context "when logged in" do
        before do
          sign_in_as(user_session)
          60.times { post_link }
        end

        it "allows 60 requests" do
          expect(response).to have_http_status(:created)
        end

        it "rejects the 61st request" do
          expect { post_link }.not_to change(Link, :count)
          expect(response).to have_http_status(:too_many_requests)
        end

        it "counts requests per minute" do
          expect(Rails.cache).to have_received(:increment).with(anything, 1, expires_in: 1.minute).exactly(60).times
        end

        it "counts by a digest of the user ID under its own name" do
          expect(rate_limit_keys.uniq).to contain_exactly(%r{\Arate-limit:api/links:user:\h{64}\z})
        end

        it "doesn't use an unkeyed hash of the user ID" do
          expect(rate_limit_keys.first).not_to include(Digest::SHA256.hexdigest(user_session.user_id.to_s))
        end

        it "counts the user's requests from any IP" do
          post_link(from: "203.0.113.8")

          expect(response).to have_http_status(:too_many_requests)
        end

        it "counts other users separately" do
          sign_in_as(create(:session))
          post_link

          expect(response).to have_http_status(:created)
        end

        it "leaves the anonymous counter for the IP untouched" do
          cookies[:session_id] = ""
          post_link

          expect(response).to have_http_status(:created)
          expect(Link.last.user_id).to be_nil
        end
      end
    end
  end
end
