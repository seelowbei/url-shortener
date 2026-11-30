require "swagger_helper"

RSpec.describe "Links API", type: :request do
  path "/api/links" do
    post "Shorten a URL" do
      tags "Links"
      operationId "createLink"
      description "Anonymous for now. Rate limited to 10 creates a minute per client. " \
        "State-changing requests must send an allowed Origin header."
      consumes "application/json"
      produces "application/json"
      parameter name: :Origin, in: :header, required: false, schema: { type: :string },
        description: "Set by the browser; must be in ALLOWED_ORIGINS, or the request gets 403"
      parameter name: :body, in: :body, required: true, schema: { "$ref" => "#/components/schemas/LinkCreate" }

      let(:Origin) { "http://localhost:3001" }
      let(:body) { { link: { url: "https://example.com/page" } } }

      response "201", "link created" do
        schema "$ref" => "#/components/schemas/Link"

        run_test! "returns the link" do
          code = Link.sole.code

          expect(response.parsed_body).to eq(
            "code" => code,
            "short_url" => "http://localhost:3000/#{code}",
            "destination_url" => "https://example.com/page"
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

    it "creates an anonymous link" do
      expect { create_link }.to change(Link, :count).by(1)
      expect(Link.sole.user_id).to be_nil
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
        10.times { post_link }
      end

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
    end
  end
end
