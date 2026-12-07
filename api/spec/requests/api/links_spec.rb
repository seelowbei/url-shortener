require "swagger_helper"
require "support/session_cookies"
require "support/safe_browsing"

RSpec.describe "Links API", type: :request do
  include ActiveSupport::Testing::TimeHelpers
  include SessionCookies
  include SafeBrowsingHelpers

  path "/api/links" do
    get "List own links" do
      tags "Links"
      operationId "listLinks"
      description "The logged-in user's links, newest first, 25 a page. Deleted links are left out."
      produces "application/json"
      security [ session_cookie: [] ]
      parameter name: :page, in: :query, required: false, schema: { type: :integer, minimum: 1 },
        description: "Defaults to 1; a missing or invalid value means 1"

      let(:user_session) { create(:session) }
      let(:page) { 1 }

      response "200", "a page of links" do
        schema "$ref" => "#/components/schemas/LinkPage"

        before do
          sign_in_as(user_session)
          create(:link, user: user_session.user, code: "my-docs")
        end

        run_test! "returns the links and page meta" do
          expect(response.parsed_body["data"].pluck("code")).to eq([ "my-docs" ])
          expect(response.parsed_body["meta"]).to eq("page" => 1, "pages" => 1, "count" => 1)
          expect(response.parsed_body["summary"]).to eq("clicks" => 0, "active" => 1)
        end
      end

      response "401", "missing, invalid or expired session (unauthenticated)" do
        schema "$ref" => "#/components/schemas/Error"

        run_test! "returns unauthenticated" do
          expect(response.parsed_body.dig("error", "code")).to eq("unauthenticated")
        end
      end
    end

    post "Shorten a URL" do
      tags "Links"
      operationId "createLink"
      description "Open to anonymous users; a logged-in user's link belongs to their account. " \
        "An anonymous link expires 7 days after creation: it answers 404 and is then deleted. " \
        "A user may have analytics on for at most tracked_links_limit live links (422 tracking_limit_reached). " \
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
            "analytics_enabled" => false,
            "status" => "active",
            "created_at" => link.created_at.as_json,
            "expires_at" => (link.created_at + 7.days).as_json
          )
        end
      end

      response "422", "invalid URL or alias (validation_failed), alias taken (alias_taken), or URL flagged by Safe Browsing (unsafe_url)" do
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

  path "/api/links/{code}" do
    parameter name: :code, in: :path, required: true, schema: { type: :string }, description: "Case-sensitive"

    get "Link detail" do
      tags "Links"
      operationId "getLink"
      description "Only the owner sees a link. Another user's, an anonymous, a deleted and an unknown code all get " \
        "the same 404."
      produces "application/json"
      security [ session_cookie: [] ]

      let(:user_session) { create(:session) }
      let(:code) { create(:link, user: user_session.user, code: "my-docs").code }

      response "200", "the link" do
        schema "$ref" => "#/components/schemas/Link"

        before { sign_in_as(user_session) }

        run_test! "returns the link" do
          expect(response.parsed_body).to include("code" => "my-docs", "status" => "active")
        end
      end

      response "404", "not the user's link, deleted or unknown (not_found)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:code) { create(:link, user: create(:user)).code }

        before { sign_in_as(user_session) }

        run_test! "returns not_found" do
          expect(response.parsed_body["error"]).to eq("code" => "not_found", "message" => "Not found", "fields" => nil)
        end
      end

      response "401", "missing, invalid or expired session (unauthenticated)" do
        schema "$ref" => "#/components/schemas/Error"

        run_test! "returns unauthenticated" do
          expect(response.parsed_body.dig("error", "code")).to eq("unauthenticated")
        end
      end
    end

    patch "Edit a link" do
      tags "Links"
      operationId "updateLink"
      description "Change the destination, disable or enable the link, or turn analytics on or off. A new destination " \
        "is validated like a new link and scanned again. Turning analytics on past tracked_links_limit gets 422 " \
        "tracking_limit_reached. Must send an allowed Origin header."
      consumes "application/json"
      produces "application/json"
      security [ session_cookie: [] ]
      parameter name: :Origin, in: :header, required: false, schema: { type: :string },
        description: "Set by the browser; must be in ALLOWED_ORIGINS, or the request gets 403"
      parameter name: :body, in: :body, required: true, schema: { "$ref" => "#/components/schemas/LinkUpdate" }

      let(:user_session) { create(:session) }
      let(:code) { create(:link, user: user_session.user, code: "my-docs").code }
      let(:Origin) { "http://localhost:3001" }
      let(:body) { { link: { disabled: true } } }

      before { sign_in_as(user_session) }

      response "200", "the updated link" do
        schema "$ref" => "#/components/schemas/Link"

        run_test! "returns the link" do
          expect(response.parsed_body).to include("code" => "my-docs", "status" => "disabled")
        end
      end

      response "422", "invalid destination URL (validation_failed), or URL flagged by Safe Browsing (unsafe_url)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:body) { { link: { destination_url: "ftp://example.com" } } }

        run_test! "returns the errors by field" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "validation_failed",
            "message" => "Validation failed",
            "fields" => { "destination_url" => [ "must be an http or https URL with a host" ] }
          )
        end
      end

      response "400", "missing link parameter, or a value of the wrong type" do
        schema "$ref" => "#/components/schemas/Error"

        let(:body) { { link: { disabled: "yes" } } }

        run_test! "names the parameter" do
          expect(response.parsed_body.dig("error", "message")).to eq("Missing or invalid parameter: disabled")
        end
      end

      response "404", "not the user's link, deleted or unknown (not_found)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:code) { create(:link, user: create(:user)).code }

        run_test! "returns not_found" do
          expect(response.parsed_body.dig("error", "code")).to eq("not_found")
        end
      end

      response "403", "Origin not allowed" do
        schema "$ref" => "#/components/schemas/Error"

        let(:Origin) { "https://evil.example" }

        run_test! "returns invalid_origin" do
          expect(response.parsed_body.dig("error", "code")).to eq("invalid_origin")
        end
      end
    end

    delete "Delete a link" do
      tags "Links"
      operationId "deleteLink"
      description "Soft delete: the link stops redirecting and leaves the list, and its code is never reused. " \
        "Must send an allowed Origin header."
      security [ session_cookie: [] ]
      parameter name: :Origin, in: :header, required: false, schema: { type: :string },
        description: "Set by the browser; must be in ALLOWED_ORIGINS, or the request gets 403"

      let(:user_session) { create(:session) }
      let(:code) { create(:link, user: user_session.user, code: "my-docs").code }
      let(:Origin) { "http://localhost:3001" }

      before { sign_in_as(user_session) }

      response "204", "link deleted" do
        run_test! "soft-deletes the link" do
          expect(Link.find_by(code: "my-docs").deleted_at).to be_present
        end
      end

      response "404", "not the user's link, already deleted or unknown (not_found)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:code) { create(:link, :deleted, user: user_session.user).code }

        run_test! "returns not_found" do
          expect(response.parsed_body.dig("error", "code")).to eq("not_found")
        end
      end

      response "403", "Origin not allowed" do
        schema "$ref" => "#/components/schemas/Error"

        let(:Origin) { "https://evil.example" }

        run_test! "returns invalid_origin and keeps the link" do
          expect(Link.find_by(code: "my-docs").deleted_at).to be_nil
        end
      end
    end
  end

  path "/api/links/{code}/qr.svg" do
    parameter name: :code, in: :path, required: true, schema: { type: :string }, description: "Case-sensitive"

    get "QR code" do
      tags "Links"
      operationId "getLinkQr"
      description "An SVG QR code of the link's short URL, for its owner only, disabled and flagged links included. " \
        "Another user's, an anonymous, a deleted and an unknown code all get the same 404, as JSON. " \
        "Cached privately for an hour."
      produces "image/svg+xml"
      security [ session_cookie: [] ]

      let(:user_session) { create(:session) }
      let(:code) { create(:link, user: user_session.user, code: "my-docs").code }

      response "200", "the QR code" do
        metadata[:response][:content] = { "image/svg+xml" => { schema: { type: :string } } }
        header "Cache-Control", schema: { type: :string }, description: "max-age=3600, private"

        before { sign_in_as(user_session) }

        run_test! "returns an SVG" do
          expect(response.media_type).to eq("image/svg+xml")
          expect(response.body).to include("<svg")
        end
      end

      response "404", "not the user's link, deleted or unknown (not_found)" do
        metadata[:response][:content] = { "application/json" => { schema: { "$ref" => "#/components/schemas/Error" } } }

        let(:code) { create(:link, user: create(:user)).code }

        before { sign_in_as(user_session) }

        run_test! "returns not_found" do
          expect(response.parsed_body.dig("error", "code")).to eq("not_found")
        end
      end

      response "401", "missing, invalid or expired session (unauthenticated)" do
        metadata[:response][:content] = { "application/json" => { schema: { "$ref" => "#/components/schemas/Error" } } }

        run_test! "returns unauthenticated" do
          expect(response.parsed_body.dig("error", "code")).to eq("unauthenticated")
        end
      end
    end
  end

  describe "GET /api/links" do
    subject(:list_links) { get "/api/links", params: }

    let(:user_session) { create(:session) }
    let(:user) { user_session.user }
    let(:params) { {} }

    let(:signed_in) { true }

    before { sign_in_as(user_session) if signed_in }

    def codes
      response.parsed_body["data"].pluck("code")
    end

    it "returns only the user's live links, newest first" do
      create(:link, user:, code: "older", created_at: 2.days.ago)
      create(:link, user:, code: "newer", created_at: 1.day.ago)
      create(:link, :deleted, user:, code: "gone")
      create(:link, user: create(:user), code: "theirs")
      create(:link, code: "anonymous")

      list_links

      expect(response).to have_http_status(:ok)
      expect(codes).to eq(%w[newer older])
      expect(response.parsed_body["meta"]).to eq("page" => 1, "pages" => 1, "count" => 2)
    end

    it "includes disabled and flagged links with their status" do
      create(:link, :disabled, user:, code: "off", created_at: 2.days.ago)
      create(:link, user:, code: "bad", flagged_at: Time.current, scan_status: "flagged", created_at: 1.day.ago)

      list_links

      expect(response.parsed_body["data"].map { |link| link.values_at("code", "status") })
        .to eq([ %w[bad flagged], %w[off disabled] ])
    end

    it "sums clicks and counts active links across every page, leaving out deleted and other users' links" do
      create_list(:link, 25, user:, clicks_count: 2)
      create(:link, :disabled, user:, clicks_count: 5)
      create(:link, user:, flagged_at: Time.current, scan_status: "flagged", clicks_count: 7)
      create(:link, :deleted, user:, clicks_count: 100)
      create(:link, user: create(:user), clicks_count: 1000)

      list_links

      expect(codes.size).to eq(25)
      expect(response.parsed_body["summary"]).to eq("clicks" => 62, "active" => 25)
    end

    it "orders links created at the same time by newest ID" do
      created_at = 1.day.ago
      first = create(:link, user:, created_at:)
      second = create(:link, user:, created_at:)

      list_links

      expect(codes).to eq([ second.code, first.code ])
    end

    context "with more than one page" do
      before do
        26.times { |n| create(:link, user:, code: format("code%02d", n), created_at: n.minutes.ago) }
      end

      it "returns 25 links on the first page" do
        list_links

        expect(codes.size).to eq(25)
        expect(codes.first).to eq("code00")
        expect(response.parsed_body["meta"]).to eq("page" => 1, "pages" => 2, "count" => 26)
      end

      context "when asking for page 2" do
        let(:params) { { page: 2 } }

        it "returns the rest" do
          list_links

          expect(codes).to eq(%w[code25])
          expect(response.parsed_body["meta"]).to eq("page" => 2, "pages" => 2, "count" => 26)
        end
      end

      context "when the page is past the last one" do
        let(:params) { { page: 9 } }

        it "returns an empty page" do
          list_links

          expect(response).to have_http_status(:ok)
          expect(codes).to be_empty
          expect(response.parsed_body["meta"]).to eq("page" => 9, "pages" => 2, "count" => 26)
        end
      end

      [ "0", "-1", "abc", [ "2" ] ].each do |value|
        context "when the page is #{value.inspect}" do
          let(:params) { { page: value } }

          it "returns the first page" do
            list_links

            expect(response).to have_http_status(:ok)
            expect(response.parsed_body.dig("meta", "page")).to eq(1)
          end
        end
      end
    end

    context "without links" do
      it "returns an empty first page" do
        list_links

        expect(response.parsed_body).to eq(
          "data" => [], "meta" => { "page" => 1, "pages" => 1, "count" => 0 }, "summary" => { "clicks" => 0, "active" => 0 }
        )
      end
    end

    context "when logged out" do
      let(:signed_in) { false }

      it "responds with 401" do
        list_links

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end

  describe "GET /api/links/:code" do
    subject(:show_link) { get "/api/links/#{code}" }

    let(:user_session) { create(:session) }
    let(:user) { user_session.user }
    let(:code) { "my-docs" }
    let(:signed_in) { true }

    before { sign_in_as(user_session) if signed_in }

    it "returns the user's link" do
      link = create(:link, user:, code: "my-docs", custom_alias: true, clicks_count: 7)

      show_link

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to eq(
        "code" => "my-docs",
        "short_url" => "http://localhost:3000/my-docs",
        "destination_url" => "https://example.com/page",
        "custom_alias" => true,
        "clicks_count" => 7,
        "analytics_enabled" => false,
        "status" => "active",
        "created_at" => link.created_at.as_json,
        "expires_at" => nil
      )
    end

    it "returns a disabled link" do
      create(:link, :disabled, user:, code: "my-docs")

      show_link

      expect(response.parsed_body["status"]).to eq("disabled")
    end

    {
      "another user's link" => -> { create(:link, user: create(:user), code: "my-docs") },
      "an anonymous link" => -> { create(:link, code: "my-docs") },
      "a deleted link" => -> { create(:link, :deleted, user:, code: "my-docs") },
      "the same code in another case" => -> { create(:link, user:, code: "MY-DOCS") },
      "an unknown code" => -> { }
    }.each do |description, setup|
      context "with #{description}" do
        before { instance_exec(&setup) }

        it "responds with the same 404" do
          show_link

          expect(response).to have_http_status(:not_found)
          expect(response.parsed_body["error"]).to eq("code" => "not_found", "message" => "Not found", "fields" => nil)
        end
      end
    end

    context "when logged out" do
      let(:signed_in) { false }

      before { create(:link, user:, code: "my-docs") }

      it "responds with 401" do
        show_link

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end

  describe "PATCH /api/links/:code" do
    subject(:update_link) { patch "/api/links/#{code}", params:, headers:, as: :json }

    let(:user_session) { create(:session) }
    let(:user) { user_session.user }
    let(:code) { "my-docs" }
    let(:headers) { { "Origin" => "http://localhost:3001" } }
    let(:params) { { link: { destination_url: "https://example.org/new" } } }
    let!(:link) do
      create(:link, user:, code: "my-docs", scan_status: "clean", last_scanned_at: 1.day.ago, created_at: 1.day.ago)
    end

    let(:signed_in) { true }

    before { sign_in_as(user_session) if signed_in }

    it "changes the destination and marks the link for a new scan" do
      update_link

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include("destination_url" => "https://example.org/new", "status" => "active")
      expect(link.reload).to have_attributes(destination_url: "https://example.org/new", scan_status: "pending")
    end

    it "redirects to the new destination" do
      update_link
      get "/my-docs"

      expect(response).to redirect_to("https://example.org/new")
    end

    context "when disabling" do
      let(:params) { { link: { disabled: true } } }

      it "stops the redirect and keeps the rest" do
        update_link
        get "/my-docs"

        expect(response).to have_http_status(:not_found)
        expect(link.reload).to have_attributes(destination_url: "https://example.com/page", scan_status: "clean")
      end
    end

    context "when turning analytics on while three other links have it" do
      let(:params) { { link: { analytics_enabled: true } } }

      before { create_list(:link, 3, user:, analytics_enabled: true) }

      it "refuses with tracking_limit_reached and keeps analytics off" do
        update_link

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.dig("error", "code")).to eq("tracking_limit_reached")
        expect(link.reload.analytics_enabled).to be(false)
      end
    end

    context "when turning analytics on while only deleted or other users' links have it" do
      let(:params) { { link: { analytics_enabled: true } } }

      before do
        create_list(:link, 3, :deleted, user:, analytics_enabled: true)
        create_list(:link, 3, user: create(:user), analytics_enabled: true)
      end

      it "turns it on" do
        update_link

        expect(response).to have_http_status(:ok)
        expect(link.reload.analytics_enabled).to be(true)
      end
    end

    context "when enabling a disabled link" do
      let(:params) { { link: { disabled: false } } }

      before { link.update!(disabled_at: 1.day.ago) }

      it "restores the redirect" do
        update_link
        get "/my-docs"

        expect(response).to redirect_to("https://example.com/page")
      end
    end

    context "when turning analytics on" do
      let(:params) { { link: { analytics_enabled: true } } }

      it "saves it" do
        update_link

        expect(response.parsed_body["analytics_enabled"]).to be(true)
        expect(link.reload.analytics_enabled).to be(true)
      end
    end

    context "when sending only the removed stats_public key" do
      let(:params) { { link: { stats_public: false } } }

      it "responds with 400 and saves nothing" do
        expect { update_link }.not_to(change { link.reload.attributes })
        expect(response).to have_http_status(:bad_request)
      end
    end

    context "when editing a flagged link" do
      before { link.update!(scan_status: "flagged", flagged_at: Time.current, flag_reason: "MALWARE") }

      it "clears the flag for the new destination" do
        update_link

        expect(response.parsed_body["status"]).to eq("active")
        expect(link.reload).to have_attributes(scan_status: "pending", flagged_at: nil, flag_reason: nil)
      end
    end

    context "with Safe Browsing configured" do
      around { |example| with_safe_browsing_key { example.run } }

      context "when the new destination is clean" do
        before { stub_safe_browsing }

        it "saves it as scanned clean without a follow-up scan" do
          expect { update_link }.not_to have_enqueued_job(ScanLinkJob)
          expect(response).to have_http_status(:ok)
          expect(link.reload).to have_attributes(destination_url: "https://example.org/new", scan_status: "clean")
        end
      end

      context "when the new destination is flagged" do
        before { stub_safe_browsing("https://example.org/new" => "SOCIAL_ENGINEERING") }

        it "returns 422 unsafe_url keyed destination_url" do
          update_link

          expect(response).to have_http_status(:unprocessable_content)
          expect(response.parsed_body["error"]).to eq(
            "code" => "unsafe_url",
            "message" => "This URL is flagged as unsafe",
            "fields" => { "destination_url" => [ "is flagged as unsafe by Google Safe Browsing" ] }
          )
        end

        it "saves nothing" do
          update_link

          expect(link.reload).to have_attributes(destination_url: "https://example.com/page", scan_status: "clean")
        end
      end

      context "when Safe Browsing times out" do
        before { stub_safe_browsing_timeout }

        it "saves the destination as pending and enqueues a scan" do
          expect { update_link }.to have_enqueued_job(ScanLinkJob).with(link.id)
          expect(response).to have_http_status(:ok)
          expect(link.reload).to have_attributes(destination_url: "https://example.org/new", scan_status: "pending")
        end
      end

      context "when the destination doesn't change" do
        let(:params) { { link: { disabled: true } } }

        it "doesn't call Safe Browsing" do
          update_link

          expect(a_request(:post, SafeBrowsingHelpers::SAFE_BROWSING_URL)).not_to have_been_made
        end
      end
    end

    context "with an invalid destination" do
      let(:params) { { link: { destination_url: "https://localhost/loop", disabled: true } } }

      it "responds with 422 on destination_url and saves nothing" do
        update_link

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.dig("error", "fields")).to eq(
          "destination_url" => [ "can't point to the short link domain" ]
        )
        expect(link.reload).to have_attributes(destination_url: "https://example.com/page", disabled_at: nil)
      end
    end

    context "with an empty destination" do
      let(:params) { { link: { destination_url: nil } } }

      it "responds with 422" do
        update_link

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.dig("error", "fields").keys).to eq([ "destination_url" ])
      end
    end

    {
      "a non-boolean disabled" => [ { disabled: "true" }, "disabled" ],
      "a null analytics_enabled" => [ { analytics_enabled: nil }, "analytics_enabled" ],
      "a non-string destination" => [ { destination_url: 42 }, "destination_url" ]
    }.each do |description, (attributes, name)|
      context "with #{description}" do
        let(:params) { { link: attributes } }

        it "responds with 400 naming the parameter and saves nothing" do
          expect { update_link }.not_to(change { link.reload.attributes })

          expect(response).to have_http_status(:bad_request)
          expect(response.parsed_body.dig("error", "message")).to eq("Missing or invalid parameter: #{name}")
        end
      end
    end

    context "with only unknown keys" do
      let(:params) { { link: { code: "other" } } }

      it "responds with 400" do
        update_link

        expect(response).to have_http_status(:bad_request)
        expect(link.reload.code).to eq("my-docs")
      end
    end

    {
      "another user's link" => -> { create(:link, user: create(:user), code: "theirs") },
      "an anonymous link" => -> { create(:link, code: "theirs") },
      "a deleted link" => -> { create(:link, :deleted, user:, code: "theirs") }
    }.each do |description, setup|
      context "with #{description}" do
        let(:code) { "theirs" }

        before { instance_exec(&setup) }

        it "responds with 404 and changes nothing" do
          update_link

          expect(response).to have_http_status(:not_found)
          expect(Link.find_by(code: "theirs").destination_url).to eq("https://example.com/page")
        end
      end
    end

    context "when logged out" do
      let(:signed_in) { false }

      it "responds with 401" do
        update_link

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context "with a form body" do
      it "responds with 415" do
        patch "/api/links/my-docs", params: "link[disabled]=true",
          headers: headers.merge("Content-Type" => "application/x-www-form-urlencoded")

        expect(response).to have_http_status(:unsupported_media_type)
        expect(link.reload.disabled_at).to be_nil
      end
    end
  end

  describe "DELETE /api/links/:code" do
    subject(:delete_link) { delete "/api/links/#{code}", headers: }

    let(:user_session) { create(:session) }
    let(:user) { user_session.user }
    let(:code) { "my-docs" }
    let(:headers) { { "Origin" => "http://localhost:3001" } }
    let!(:link) { create(:link, user:, code: "my-docs") }

    before { sign_in_as(user_session) }

    it "soft-deletes the link" do
      delete_link

      expect(response).to have_http_status(:no_content)
      expect(link.reload.deleted_at).to be_present
    end

    it "stops the redirect, the detail and the listing" do
      delete_link

      get "/my-docs"
      expect(response).to have_http_status(:not_found)

      get "/api/links/my-docs"
      expect(response).to have_http_status(:not_found)

      get "/api/links"
      expect(response.parsed_body["data"]).to be_empty
    end

    it "keeps the code reserved" do
      delete_link
      post "/api/links", params: { link: { url: "https://example.org", alias: "my-docs" } }, headers:, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("alias_taken")
    end

    it "responds with 404 the second time" do
      delete_link
      delete "/api/links/my-docs", headers: headers

      expect(response).to have_http_status(:not_found)
    end

    context "with another user's link" do
      let(:code) { "theirs" }

      before { create(:link, user: create(:user), code: "theirs") }

      it "responds with 404 and keeps the link" do
        delete_link

        expect(response).to have_http_status(:not_found)
        expect(Link.find_by(code: "theirs").deleted_at).to be_nil
      end
    end

    context "without an Origin" do
      let(:headers) { {} }

      it "responds with 403 and keeps the link" do
        delete_link

        expect(response).to have_http_status(:forbidden)
        expect(link.reload.deleted_at).to be_nil
      end
    end
  end

  describe "GET /api/links/:code/qr.svg" do
    subject(:get_qr) { get "/api/links/#{code}/qr.svg" }

    let(:user_session) { create(:session) }
    let(:user) { user_session.user }
    let(:code) { "my-docs" }
    let(:signed_in) { true }

    before { sign_in_as(user_session) if signed_in }

    it "returns an SVG QR code of the short URL" do
      create(:link, user:, code: "my-docs")
      allow(RQRCode::QRCode).to receive(:new).and_call_original

      get_qr

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("image/svg+xml")
      expect(Nokogiri::XML(response.body).root.name).to eq("svg")
      expect(RQRCode::QRCode).to have_received(:new).with("http://localhost:3000/my-docs")
    end

    it "sizes the SVG to the modules plus a four-module quiet zone" do
      create(:link, user:, code: "my-docs")

      get_qr

      svg = Nokogiri::XML(response.body).root
      expect(svg.attributes.transform_values(&:value)).to include(
        "width" => "328", "height" => "328", "viewBox" => "0 0 328 328"
      )
    end

    it "is cached privately for an hour" do
      create(:link, user:, code: "my-docs")

      get_qr

      expect(response.headers["Cache-Control"]).to eq("max-age=3600, private")
    end

    it "answers without the extension too" do
      create(:link, user:, code: "my-docs")

      get "/api/links/my-docs/qr"

      expect(response.media_type).to eq("image/svg+xml")
    end

    %w[png json].each do |format|
      it "responds to the #{format} format with the JSON 404" do
        create(:link, user:, code: "my-docs")

        get "/api/links/my-docs/qr.#{format}"

        expect(response).to have_http_status(:not_found)
        expect(response.media_type).to eq("application/json")
        expect(response.parsed_body["error"]).to eq("code" => "not_found", "message" => "Not found", "fields" => nil)
      end
    end

    {
      "disabled" => { disabled: true },
      "flagged" => { scan_status: "flagged", flagged_at: Time.current }
    }.each do |status, attributes|
      it "returns the QR code of a #{status} link" do
        expect(create(:link, user:, code: "my-docs", **attributes).status).to eq(status)

        get_qr

        expect(response).to have_http_status(:ok)
        expect(response.media_type).to eq("image/svg+xml")
      end
    end

    {
      "another user's link" => -> { create(:link, user: create(:user), code: "my-docs") },
      "an anonymous link" => -> { create(:link, code: "my-docs") },
      "a deleted link" => -> { create(:link, :deleted, user:, code: "my-docs") },
      "the same code in another case" => -> { create(:link, user:, code: "MY-DOCS") },
      "an unknown code" => -> { }
    }.each do |description, setup|
      context "with #{description}" do
        before { instance_exec(&setup) }

        it "responds with the same JSON 404" do
          get_qr

          expect(response).to have_http_status(:not_found)
          expect(response.media_type).to eq("application/json")
          expect(response.parsed_body["error"]).to eq("code" => "not_found", "message" => "Not found", "fields" => nil)
        end
      end
    end

    context "when logged out" do
      let(:signed_in) { false }

      before { create(:link, user:, code: "my-docs") }

      it "responds with a JSON 401" do
        get_qr

        expect(response).to have_http_status(:unauthorized)
        expect(response.media_type).to eq("application/json")
        expect(response.parsed_body.dig("error", "code")).to eq("unauthenticated")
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

    context "with Safe Browsing configured" do
      around { |example| with_safe_browsing_key { example.run } }

      context "when the URL is clean" do
        before { stub_safe_browsing }

        it "saves the link as scanned clean without a follow-up scan" do
          expect { create_link }.not_to have_enqueued_job(ScanLinkJob)
          expect(response).to have_http_status(:created)
          expect(Link.sole).to have_attributes(scan_status: "clean", last_scanned_at: be_present)
        end
      end

      context "when the URL is flagged" do
        before { stub_safe_browsing("https://example.com/page" => "MALWARE") }

        it "returns 422 unsafe_url" do
          create_link

          expect(response).to have_http_status(:unprocessable_content)
          expect(response.parsed_body["error"]).to eq(
            "code" => "unsafe_url",
            "message" => "This URL is flagged as unsafe",
            "fields" => { "url" => [ "is flagged as unsafe by Google Safe Browsing" ] }
          )
        end

        it "saves nothing" do
          expect { create_link }.not_to change(Link, :count)
        end
      end

      context "when the aliased URL is flagged" do
        let(:params) { { link: { url: "https://example.com/page", alias: "my-docs" } } }

        before { stub_safe_browsing("https://example.com/page" => "MALWARE") }

        it "returns 422 unsafe_url without alias errors" do
          create_link

          expect(response.parsed_body["error"]).to include("code" => "unsafe_url", "fields" => { "url" => [ "is flagged as unsafe by Google Safe Browsing" ] })
        end
      end

      context "when Safe Browsing times out" do
        before { stub_safe_browsing_timeout }

        it "saves the link as pending and enqueues a scan" do
          expect { create_link }.to have_enqueued_job(ScanLinkJob)
          expect(response).to have_http_status(:created)
          expect(Link.sole.scan_status).to eq("pending")
        end
      end

      context "when Safe Browsing returns an error" do
        before { stub_request(:post, SafeBrowsingHelpers::SAFE_BROWSING_URL).to_return(status: 500) }

        it "fails open" do
          create_link

          expect(response).to have_http_status(:created)
          expect(Link.sole.scan_status).to eq("pending")
        end
      end

      context "with an invalid URL" do
        let(:params) { { link: { url: "ftp://example.com" } } }

        it "returns validation errors without calling Safe Browsing" do
          create_link

          expect(response.parsed_body.dig("error", "code")).to eq("validation_failed")
          expect(a_request(:post, SafeBrowsingHelpers::SAFE_BROWSING_URL)).not_to have_been_made
        end
      end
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
          "code", "short_url", "destination_url", "custom_alias", "clicks_count", "analytics_enabled", "status", "created_at", "expires_at"
        )
      end

      it "leaves analytics off by default" do
        create_link

        expect([ response.parsed_body["analytics_enabled"], Link.sole.analytics_enabled ]).to eq([ false, false ])
      end

      context "with analytics on" do
        let(:params) { { link: { url: "https://example.com/page", analytics_enabled: true } } }

        it "saves it" do
          create_link

          expect([ response.parsed_body["analytics_enabled"], Link.sole.analytics_enabled ]).to eq([ true, true ])
        end

        it "never expires" do
          create_link

          expect(response.parsed_body["expires_at"]).to be_nil
        end
      end

      context "with analytics on when three links already have it" do
        let(:params) { { link: { url: "https://example.com/page", analytics_enabled: true } } }

        before { create_list(:link, 3, user: user_session.user, analytics_enabled: true) }

        it "refuses with tracking_limit_reached and saves nothing" do
          expect { create_link }.not_to change(Link, :count)

          expect(response).to have_http_status(:unprocessable_content)
          expect(response.parsed_body["error"]).to include(
            "code" => "tracking_limit_reached",
            "fields" => { "analytics_enabled" => [ "can be on for at most 3 links at a time" ] }
          )
        end

        it "still creates the link with analytics off" do
          post "/api/links", params: { link: { url: "https://example.com/page" } }, headers:, as: :json

          expect(response).to have_http_status(:created)
        end
      end

      context "with analytics on for an unlimited account" do
        let(:params) { { link: { url: "https://example.com/page", analytics_enabled: true } } }

        around do |example|
          original = Rails.configuration.x.unlimited_tracking_emails
          Rails.configuration.x.unlimited_tracking_emails = [ user_session.user.email ]
          example.run
        ensure
          Rails.configuration.x.unlimited_tracking_emails = original
        end

        before { create_list(:link, 3, user: user_session.user, analytics_enabled: true) }

        it "creates a fourth tracked link" do
          create_link

          expect(response).to have_http_status(:created)
          expect(user_session.user.links.tracked.count).to eq(4)
        end
      end

      context "with a non-boolean analytics_enabled" do
        let(:params) { { link: { url: "https://example.com/page", analytics_enabled: "yes" } } }

        it "responds with 400 and saves nothing" do
          create_link

          expect(response).to have_http_status(:bad_request)
          expect(Link.count).to eq(0)
        end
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
