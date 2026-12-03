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
