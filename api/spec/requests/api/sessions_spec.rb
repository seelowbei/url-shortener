require "swagger_helper"
require "support/session_cookies"
require "support/auth_endpoint_examples"

RSpec.describe "Sessions API", type: :request do
  include SessionCookies
  include ActiveSupport::Testing::TimeHelpers

  path "/api/session" do
    post "Log in" do
      tags "Auth"
      operationId "logIn"
      description "Starts a new session and sets the session_id cookie, which expires 30 days later. " \
        "Rate limited to 10 requests per 3 minutes per client and 10 attempts an hour per account. " \
        "Must send an allowed Origin header."
      consumes "application/json"
      produces "application/json"
      security []
      parameter name: :Origin, in: :header, required: false, schema: { type: :string },
        description: "Set by the browser; must be in ALLOWED_ORIGINS, or the request gets 403"
      parameter name: :body, in: :body, required: true, schema: { "$ref" => "#/components/schemas/SessionCreate" }

      let(:Origin) { "http://localhost:3001" }
      let(:body) { { session: { email: "user@example.com", password: "correct-horse-battery" } } }

      before { create(:user, email: "user@example.com") }

      response "201", "logged in" do
        schema "$ref" => "#/components/schemas/User"

        run_test! "returns the user" do
          expect(response.parsed_body).to eq("email" => "user@example.com", "has_password" => true, "tracked_links_limit" => 3)
        end
      end

      response "400", "missing or invalid parameter" do
        schema "$ref" => "#/components/schemas/Error"

        let(:body) { { email: "user@example.com" } }

        run_test! "names the parameter" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "bad_request", "message" => "Missing or invalid parameter: session", "fields" => nil
          )
        end
      end

      response "401", "unknown email address or wrong password (invalid_credentials)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:body) { { session: { email: "user@example.com", password: "wrong" } } }

        run_test! "returns invalid_credentials" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "invalid_credentials", "message" => "Wrong email address or password", "fields" => nil
          )
        end
      end

      response "403", "Origin not allowed" do
        schema "$ref" => "#/components/schemas/Error"

        let(:Origin) { "https://evil.example" }

        run_test! "starts no session" do
          expect(response.parsed_body.dig("error", "code")).to eq("invalid_origin")
          expect(Session.count).to eq(0)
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

    delete "Log out" do
      tags "Auth"
      operationId "logOut"
      description "Deletes the session and clears the session_id cookie. Must send an allowed Origin header."
      produces "application/json"
      security [ session_cookie: [] ]
      parameter name: :Origin, in: :header, required: false, schema: { type: :string },
        description: "Set by the browser; must be in ALLOWED_ORIGINS, or the request gets 403"

      let(:Origin) { "http://localhost:3001" }
      let(:user_session) { create(:session) }

      response "204", "logged out" do
        before { sign_in_as(user_session) }

        run_test! "deletes the session and clears the cookie" do
          expect(Session).not_to exist(user_session.id)
          expect(session_cookie_line).to match(/\Asession_id=;.*path=\/.*expires=Thu, 01 Jan 1970/i)
        end
      end

      response "401", "missing, invalid or expired session (unauthenticated)" do
        schema "$ref" => "#/components/schemas/Error"

        run_test! "returns unauthenticated" do
          expect(response.parsed_body.dig("error", "code")).to eq("unauthenticated")
        end
      end

      response "403", "Origin not allowed" do
        schema "$ref" => "#/components/schemas/Error"

        let(:Origin) { "https://evil.example" }

        before { sign_in_as(user_session) }

        run_test! "keeps the session" do
          expect(response.parsed_body.dig("error", "code")).to eq("invalid_origin")
          expect(Session).to exist(user_session.id)
        end
      end
    end
  end

  describe "DELETE /api/session" do
    it "forbids storing the response" do
      delete "/api/session", headers: { "Origin" => "http://localhost:3001", "Cookie" => "session_id=#{create(:session).token}" }

      expect(response).to have_http_status(:no_content)
      expect(response.headers["Cache-Control"]).to eq("no-store")
    end

    it "clears the production cookie with Secure, as the __Host- prefix requires" do
      allow(Rails.configuration.x).to receive(:session_cookie).and_return("__Host-session_id")
      https!

      delete "/api/session", headers: { "Origin" => "http://localhost:3001", "Cookie" => "__Host-session_id=#{create(:session).token}" }

      expect(response).to have_http_status(:no_content)
      expect(response.headers["Set-Cookie"]).to match(/\A__Host-session_id=;.*path=\/.*secure/i)
    end

    it "checks the Origin before the session" do
      delete "/api/session", headers: { "Origin" => "https://evil.example" }

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "credentials" do
    before { create(:user, email: "user@example.com") }

    it_behaves_like "a credentials endpoint", "/api/session", :session
  end

  describe "per-account rate limit" do
    let(:store) { ActiveSupport::Cache::MemoryStore.new }
    let(:rate_limit_keys) { [] }
    let(:headers) { { "Origin" => "http://localhost:3001" } }

    def log_in(email: "user@example.com", password: "wrong", from: "203.0.113.7")
      post "/api/session", params: { session: { email:, password: } }, headers: headers.merge("REMOTE_ADDR" => from),
        as: :json
    end

    before do
      create(:user, email: "user@example.com")
      allow(Rails.cache).to receive(:increment) do |cache_key, *args, **options|
        rate_limit_keys << cache_key
        store.increment(cache_key, *args, **options)
      end
      10.times { |n| log_in(from: "203.0.113.#{n}") }
    end

    it "allows 10 attempts an hour on one account from different IPs" do
      expect(response).to have_http_status(:unauthorized)
      expect(Rails.cache).to have_received(:increment).with(/:email:/, 1, expires_in: 1.hour).exactly(10).times
    end

    it "rejects the 11th, even with the right password from a new IP" do
      log_in(password: "correct-horse-battery", from: "198.51.100.1")

      expect(response).to have_http_status(:too_many_requests)
      expect(Session.count).to eq(0)
    end

    it "still lets a device that logged into the account before log in" do
      cookies[:device_id] = known_device_cookie(User.sole)

      log_in(password: "correct-horse-battery", from: "198.51.100.1")

      expect(response).to have_http_status(:created)
    end

    it "gives a known device its own counter" do
      cookies[:device_id] = known_device_cookie(User.sole)

      10.times { |n| log_in(from: "198.51.100.#{n}") }
      log_in(password: "correct-horse-battery", from: "198.51.100.20")

      expect(response).to have_http_status(:too_many_requests)
    end

    it "doesn't trust a device that logged into another account" do
      cookies[:device_id] = known_device_cookie(create(:user, email: "other@example.com"))

      log_in(password: "correct-horse-battery", from: "198.51.100.1")

      expect(response).to have_http_status(:too_many_requests)
    end

    it "doesn't trust a tampered device cookie" do
      cookies[:device_id] = "#{known_device_cookie(create(:user, email: "other@example.com"))}x"

      log_in(password: "correct-horse-battery", from: "198.51.100.1")

      expect(response).to have_http_status(:too_many_requests)
    end

    it "counts the email address in any case and spacing as one account" do
      log_in(email: " USER@Example.com ", from: "198.51.100.1")

      expect(response).to have_http_status(:too_many_requests)
    end

    it "counts other accounts separately" do
      log_in(email: "other@example.com", from: "198.51.100.1")

      expect(response).to have_http_status(:unauthorized)
    end

    it "doesn't put the email address in the key" do
      expect(rate_limit_keys.grep(/:email:/).uniq).to contain_exactly(match(%r{\Arate-limit:api/sessions:email:\h{64}\z}))
    end

    [ nil, 1, "\xFF".b ].each do |email|
      it "doesn't count requests without a usable email address (#{email.inspect})" do
        body = email.is_a?(String) ? "{\"session\":{\"email\":\"\xFF\"}}".b : { session: { email: } }.to_json
        post "/api/session", params: body, headers: headers.merge("Content-Type" => "application/json", "REMOTE_ADDR" => "198.51.100.9")

        expect(response).to have_http_status(:bad_request).or have_http_status(:unauthorized)
        expect(rate_limit_keys.grep(/:email:/).size).to eq(10)
      end
    end
  end

  describe "POST /api/session" do
    let!(:user) { create(:user, email: "user@example.com") }
    let(:headers) { { "Origin" => "http://localhost:3001" } }

    def log_in(email: "user@example.com", password: "correct-horse-battery")
      post "/api/session", params: { session: { email:, password: }.compact }, headers:, as: :json
    end

    it "ignores the case of the email address and surrounding spaces" do
      log_in(email: " USER@example.com ")

      expect(response).to have_http_status(:created)
    end

    it "remembers the device for a year in an encrypted, HttpOnly cookie" do
      freeze_time do
        log_in

        expect(device_cookie_line).to match(/\Adevice_id=[^;]+;.*path=\/.*httponly.*samesite=lax/i)
        expect(device_cookie_line).to include("expires=#{1.year.from_now.httpdate}")
      end
    end

    it "keeps the device ID when the device logs in again" do
      cookies[:device_id] = known_device_cookie(user, device_id: "same-device")

      log_in

      jar = ActionDispatch::Request.new(Rails.application.env_config.dup).cookie_jar
      jar[:device_id] = cookies[:device_id]
      expect(jar.encrypted[:device_id]).to eq([ user.id, "same-device" ])
    end

    it "sets no device cookie for a failed login" do
      log_in(password: "wrong")

      expect(device_cookie_line).to be_nil
    end

    it "stores the user agent" do
      post "/api/session", params: { session: { email: "user@example.com", password: "correct-horse-battery" } },
        headers: headers.merge("User-Agent" => "Test/1.0"), as: :json

      expect(Session.sole).to have_attributes(user:, user_agent: "Test/1.0")
    end

    it "doesn't expose the password or its digest" do
      log_in

      expect(response.parsed_body.keys).to eq(%w[email has_password tracked_links_limit])
      expect(response.body).not_to match(/digest|\$2a/)
    end

    it "responds identically to an unknown email address and a wrong password" do
      log_in(password: "wrong")
      wrong_password = [ response.status, response.body, session_cookie_line ]

      log_in(email: "unknown@example.com")

      expect([ response.status, response.body, session_cookie_line ]).to eq(wrong_password)
      expect(wrong_password).to match([ 401, include("invalid_credentials"), nil ])
    end

    {
      "a missing password" => { password: nil }, "an empty password" => { password: "" },
      "a missing email address" => { email: nil }, "an empty email address" => { email: "" }
    }.each do |description, credentials|
      it "responds with 401 to #{description}" do
        log_in(**credentials)

        expect(response).to have_http_status(:unauthorized)
        expect(response.parsed_body.dig("error", "code")).to eq("invalid_credentials")
      end
    end

    it "rejects a 72-byte password with extra bytes" do
      create(:user, email: "long@example.com", password: "a" * 72)

      log_in(email: "long@example.com", password: "a" * 73)

      expect(response).to have_http_status(:unauthorized)
    end

    context "with a cookie from an existing session" do
      let!(:existing) { create(:session, user:) }

      before { sign_in_as(existing) }

      it "starts a new session instead of reusing it" do
        expect { log_in }.to change(Session, :count).by(1)
        expect(cookies[:session_id]).not_to eq(existing.token)

        delete "/api/session", headers: headers

        expect(Session.all).to contain_exactly(existing)
      end
    end
  end
end
