require "swagger_helper"
require "support/session_cookies"

RSpec.describe "Me API", type: :request do
  include ActiveSupport::Testing::TimeHelpers
  include SessionCookies

  let(:user) { create(:user, email: "user@example.com") }
  let(:user_session) { create(:session, user:) }

  path "/api/me" do
    get "Current user" do
      tags "Auth"
      operationId "getMe"
      produces "application/json"
      security [ session_cookie: [] ]

      response "200", "the logged-in user" do
        schema "$ref" => "#/components/schemas/User"

        before { sign_in_as(user_session) }

        run_test! "returns the user" do
          expect(response.parsed_body).to eq("email" => "user@example.com", "has_password" => true)
        end
      end

      response "401", "missing, invalid or expired session (unauthenticated)" do
        schema "$ref" => "#/components/schemas/Error"

        run_test! "returns unauthenticated" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "unauthenticated", "message" => "Log in to continue", "fields" => nil
          )
        end
      end
    end

    delete "Delete the account" do
      tags "Auth"
      operationId "deleteMe"
      description "Permanently deletes the user and their sessions, soft-deletes and detaches their links (their codes " \
        "stay taken and answer 404), and clears the session cookie. Confirm with the current password, or with " \
        "google_credential for an account without a password. The demo account can't be deleted. Rate limited to " \
        "10 requests an hour per user. Must send an allowed Origin header."
      consumes "application/json"
      produces "application/json"
      security [ session_cookie: [] ]
      parameter name: :Origin, in: :header, required: false, schema: { type: :string },
        description: "Set by the browser; must be in ALLOWED_ORIGINS, or the request gets 403"
      parameter name: :body, in: :body, required: true, schema: { "$ref" => "#/components/schemas/AccountDelete" }

      let(:Origin) { "http://localhost:3001" }
      let(:body) { { account: { password: "correct-horse-battery" } } }

      before { sign_in_as(user_session) }

      response "204", "account deleted" do
        run_test! "deletes the user and clears the cookie" do
          expect(User).not_to exist(user.id)
          expect(session_cookie_line).to match(/\Asession_id=;.*expires=Thu, 01 Jan 1970/i)
        end
      end

      response "400", "missing or invalid parameter" do
        schema "$ref" => "#/components/schemas/Error"

        let(:body) { { account: { password: 123 } } }

        run_test! "names the parameter" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "bad_request", "message" => "Missing or invalid parameter: password", "fields" => nil
          )
        end
      end

      response "401", "missing, invalid or expired session (unauthenticated)" do
        schema "$ref" => "#/components/schemas/Error"

        before { cookies[:session_id] = "junk" }

        run_test! "deletes nothing" do
          expect(response.parsed_body.dig("error", "code")).to eq("unauthenticated")
          expect(User).to exist(user.id)
        end
      end

      response "403", "Origin not allowed (invalid_origin), or the demo account (demo_account)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:user) { create(:user, email: User::DEMO_EMAIL) }

        run_test! "returns demo_account" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "demo_account", "message" => "The demo account can't be changed or deleted", "fields" => nil
          )
          expect(User).to exist(user.id)
        end
      end

      response "422", "wrong password or Google account (confirmation_failed)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:body) { { account: { password: "wrong-password-123" } } }

        run_test! "deletes nothing" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "confirmation_failed", "message" => "Wrong password or Google account", "fields" => nil
          )
          expect(User).to exist(user.id)
          expect(session_cookie_line).to be_nil
        end
      end

      response "429", "rate limited" do
        schema "$ref" => "#/components/schemas/Error"

        before { allow(Rails.cache).to receive(:increment).and_return(11) }

        run_test! "returns rate_limited" do
          expect(response.parsed_body.dig("error", "code")).to eq("rate_limited")
          expect(User).to exist(user.id)
        end
      end

      response "503", "Google's signing keys couldn't be fetched (google_unavailable)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:user) { create(:user, email: "user@example.com", google_uid: "google-sub", password: nil) }
        let(:body) { { account: { google_credential: "id-token" } } }

        before { allow(Google::IdTokenVerifier).to receive(:call).and_return(Result.failure(:unavailable)) }

        run_test! "returns google_unavailable" do
          expect(response.parsed_body.dig("error", "code")).to eq("google_unavailable")
          expect(User).to exist(user.id)
        end
      end
    end
  end

  describe "DELETE /api/me" do
    let(:headers) { { "Origin" => "http://localhost:3001" } }

    def delete_account(body: { account: { password: "correct-horse-battery" } }, origin: headers["Origin"])
      delete "/api/me", params: body, headers: { "Origin" => origin }, as: :json
    end

    before { sign_in_as(user_session) }

    it "deletes the user, their sessions and their links' destinations, and keeps the codes taken" do
      other_session = create(:session, user:)
      link = create(:link, user:, code: "shared-alias")

      delete_account

      expect(response).to have_http_status(:no_content)
      expect(response.body).to be_empty
      expect(User).not_to exist(user.id)
      expect(Session).not_to exist(other_session.id)
      expect(link.reload).to have_attributes(user_id: nil, destination_url: "", deleted_at: be_present)

      get "/shared-alias"
      expect(response).to have_http_status(:not_found)

      post "/api/links", params: { link: { url: "https://example.com/new", alias: "shared-alias" } }, headers:, as: :json
      expect(response.parsed_body.dig("error", "code")).to eq("alias_taken")
    end

    it "logs the user out, and logging in again fails" do
      delete_account

      get "/api/me"
      expect(response).to have_http_status(:unauthorized)

      post "/api/session", params: { session: { email: "user@example.com", password: "correct-horse-battery" } },
        headers:, as: :json
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_credentials")
    end

    it "forbids storing the response" do
      delete_account

      expect(response.headers["Cache-Control"]).to eq("no-store")
    end

    it "clears the production cookie with Secure" do
      allow(Rails.configuration.x).to receive(:session_cookie).and_return("__Host-session_id")
      https!

      delete "/api/me", params: { account: { password: "correct-horse-battery" } },
        headers: headers.merge("Cookie" => "__Host-session_id=#{user_session.token}"), as: :json

      expect(response).to have_http_status(:no_content)
      expect(response.headers["Set-Cookie"]).to match(/\A__Host-session_id=;.*path=\/.*secure/i)
    end

    it "rejects a disallowed origin and deletes nothing" do
      delete_account(origin: "https://evil.example")

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_origin")
      expect(User).to exist(user.id)
    end

    context "with a Google account without a password" do
      let(:user) { create(:user, email: "user@example.com", google_uid: "google-sub", password: nil) }
      let(:uid) { "google-sub" }

      before do
        identity = Google::IdTokenVerifier::Identity.new(uid:, email: "user@example.com")
        allow(Google::IdTokenVerifier).to receive(:call).and_return(Result.success(identity))
      end

      it "deletes the account with a token for the same Google account" do
        delete_account(body: { account: { google_credential: "id-token" } })

        expect(response).to have_http_status(:no_content)
        expect(User).not_to exist(user.id)
        expect(Google::IdTokenVerifier).to have_received(:call).with("id-token")
      end

      context "when the token is for another Google account" do
        let(:uid) { "other-sub" }

        it "responds with 422 and deletes nothing" do
          delete_account(body: { account: { google_credential: "id-token" } })

          expect(response).to have_http_status(:unprocessable_content)
          expect(response.parsed_body.dig("error", "code")).to eq("confirmation_failed")
          expect(User).to exist(user.id)
        end
      end
    end

    [
      [ "a number", { password: 123 }, "password" ], [ "a null byte", { password: "a\0b" }, "password" ],
      [ "an array", [ "a" ], "account" ], [ "empty", {}, "account" ], [ "missing", nil, "account" ],
      [ "only an unknown key", { email: "user@example.com" }, "account" ]
    ].each do |description, account, param|
      it "responds with 400 when account is #{description}" do
        delete_account(body: { account: }.compact)

        expect(response).to have_http_status(:bad_request)
        expect(response.parsed_body.dig("error", "message")).to eq("Missing or invalid parameter: #{param}")
        expect(User).to exist(user.id)
      end
    end

    describe "rate limit" do
      let(:store) { ActiveSupport::Cache::MemoryStore.new }
      let(:rate_limit_keys) { [] }
      let(:wrong_password) { { account: { password: "wrong-password-123" } } }

      before do
        allow(Rails.cache).to receive(:increment) do |cache_key, *args, **options|
          rate_limit_keys << cache_key
          store.increment(cache_key, *args, **options)
        end
        10.times { delete_account(body: wrong_password) }
      end

      it "allows 10 requests an hour" do
        expect(response).to have_http_status(:unprocessable_content)
        expect(Rails.cache).to have_received(:increment).with(anything, 1, expires_in: 1.hour).exactly(10).times
      end

      it "rejects the 11th request, even with the right password" do
        delete_account

        expect(response).to have_http_status(:too_many_requests)
        expect(User).to exist(user.id)
      end

      it "counts other users separately" do
        sign_in_as(create(:session))
        delete_account(body: wrong_password)

        expect(response).to have_http_status(:unprocessable_content)
      end

      it "keys the counter by an HMAC of the user, not the IP" do
        expect(rate_limit_keys.uniq).to contain_exactly(match(%r{\Arate-limit:api/me:\h{64}\z}))
      end
    end
  end

  describe "GET /api/me" do
    it "returns has_password false for a Google account without a password" do
      sign_in_as(create(:session, user: create(:user, email: "google@example.com", google_uid: "google-sub", password: nil)))

      get "/api/me"

      expect(response.parsed_body).to eq("email" => "google@example.com", "has_password" => false)
    end
  end

  describe "caching" do
    it "forbids storing the user" do
      sign_in_as(user_session)
      get "/api/me"

      expect(response.headers["Cache-Control"]).to eq("no-store")
    end

    it "forbids storing a 401" do
      get "/api/me"

      expect(response.headers["Cache-Control"]).to eq("no-store")
    end
  end

  describe "session cookie" do
    let(:valid_cookie) { user_session.token }

    def get_me(cookie)
      get "/api/me", headers: { "Cookie" => "session_id=#{cookie}" }
    end

    shared_examples "unauthenticated" do
      it "responds with 401" do
        expect(response).to have_http_status(:unauthorized)
        expect(response.parsed_body.dig("error", "code")).to eq("unauthenticated")
      end
    end

    shared_examples "stale cookie" do
      it "deletes the cookie" do
        expect(session_cookie_line).to match(/\Asession_id=;.*path=\/.*expires=Thu, 01 Jan 1970/i)
      end
    end

    context "with the session's token" do
      before { get_me(valid_cookie) }

      it "accepts it without setting the cookie again" do
        expect(response).to have_http_status(:ok)
        expect(session_cookie_line).to be_nil
      end
    end

    context "without a cookie" do
      before { get "/api/me" }

      include_examples "unauthenticated"

      it "sets no cookie" do
        expect(session_cookie_line).to be_nil
      end
    end

    context "with the token's digest, as stored in the database" do
      before { get_me(user_session.token_digest) }

      include_examples "unauthenticated"
    end

    context "with the session id signed by the app's key" do
      before { get_me(signed_session_cookie(user_session.id)) }

      include_examples "unauthenticated"
    end

    context "with the session id" do
      before { get_me(user_session.id) }

      include_examples "unauthenticated"
    end

    context "with the token changed in its last character" do
      before { get_me(valid_cookie.succ) }

      include_examples "unauthenticated"
      include_examples "stale cookie"
    end

    [ "junk", "", "%FF", "%00", "%", "\xFF".b, "a--#{"0" * 64}" ].each do |value|
      context "with #{value.inspect}" do
        before { get_me(value) }

        include_examples "unauthenticated"
      end
    end

    context "with a session that no longer exists" do
      before do
        cookie = valid_cookie
        user_session.destroy!
        get_me(cookie)
      end

      include_examples "unauthenticated"
      include_examples "stale cookie"
    end
  end

  describe "session expiry" do
    let(:cookie_without_expiry) { user_session.token }

    before { user_session.update_columns(created_at: Time.utc(2026, 1, 1)) }

    def get_me
      get "/api/me", headers: { "Cookie" => "session_id=#{cookie_without_expiry}" }
    end

    it "accepts a session one second before 30 days" do
      travel_to(Time.utc(2026, 1, 1) + 30.days - 1.second) { get_me }

      expect(response).to have_http_status(:ok)
    end

    it "rejects a session at exactly 30 days, even with a cookie that has no expiry" do
      travel_to(Time.utc(2026, 1, 1) + 30.days) { get_me }

      expect(response).to have_http_status(:unauthorized)
      expect(session_cookie_line).to match(/\Asession_id=;.*expires=Thu, 01 Jan 1970/i)
    end

    it "isn't renewed by use" do
      travel_to(Time.utc(2026, 1, 1) + 29.days) { get_me }

      expect(user_session.reload.created_at).to eq(Time.utc(2026, 1, 1))
      expect(session_cookie_line).to be_nil
    end
  end

  describe "stale production cookie" do
    it "is deleted with Secure, as the __Host- prefix requires" do
      allow(Rails.configuration.x).to receive(:session_cookie).and_return("__Host-session_id")
      https!

      get "/api/me", headers: { "Cookie" => "__Host-session_id=junk" }

      expect(response).to have_http_status(:unauthorized)
      expect(response.headers["Set-Cookie"]).to match(/\A__Host-session_id=;.*path=\/.*secure/i)
    end
  end

  describe "sign up, log out, log in" do
    let(:headers) { { "Origin" => "http://localhost:3001" } }
    let(:credentials) { { email: "new@example.com", password: "correct-horse-battery" } }

    before { post "/api/registrations", params: { user: credentials }, headers:, as: :json }

    it "logs in at sign-up" do
      get "/api/me"

      expect(response.parsed_body).to eq("email" => "new@example.com", "has_password" => true)
    end

    it "responds with 401 after logging out, also to the old cookie" do
      old_cookie = cookies[:session_id]
      delete "/api/session", headers: headers

      get "/api/me"
      expect(response).to have_http_status(:unauthorized)

      get "/api/me", headers: { "Cookie" => "session_id=#{old_cookie}" }
      expect(response).to have_http_status(:unauthorized)
    end

    it "can log in again" do
      delete "/api/session", headers: headers
      post "/api/session", params: { session: credentials }, headers:, as: :json

      get "/api/me"
      expect(response).to have_http_status(:ok)
    end

    it "leaves other sessions of the user logged in" do
      other = create(:session, user: User.sole)
      delete "/api/session", headers: headers

      expect(Session.all).to contain_exactly(other)
    end
  end

  describe "endpoints without authentication" do
    let(:queries) { [] }

    def record_queries(&)
      subscriber = ->(event) { queries << event.payload[:sql] }
      ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record", &)
    end

    before { sign_in_as(user_session) }

    [ "/up", "/api/health", "/missing" ].each do |path|
      it "do no session or cookie work on #{path}" do
        record_queries { get path }

        expect(queries.grep(/"sessions"|"users"/)).to be_empty
        expect(session_cookie_line).to be_nil
      end
    end
  end
end
