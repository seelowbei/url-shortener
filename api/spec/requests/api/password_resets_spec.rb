require "swagger_helper"
require "support/session_cookies"

RSpec.describe "Password resets API", type: :request do
  include SessionCookies
  include ActiveSupport::Testing::TimeHelpers

  let(:origin_header) { { "Origin" => "http://localhost:3001" } }

  path "/api/password_reset" do
    post "Request a password reset email" do
      tags "Auth"
      operationId "requestPasswordReset"
      description "Emails a link to reset the password when an account has this address. Responds the same either way. " \
        "Rate limited to 10 requests per 3 minutes per client and 3 an hour per email address. " \
        "Must send an allowed Origin header."
      consumes "application/json"
      produces "application/json"
      security []
      parameter name: :Origin, in: :header, required: false, schema: { type: :string },
        description: "Set by the browser; must be in ALLOWED_ORIGINS, or the request gets 403"
      parameter name: :body, in: :body, required: true,
        schema: { "$ref" => "#/components/schemas/PasswordResetCreate" }

      let(:Origin) { "http://localhost:3001" }
      let(:body) { { password_reset: { email: "user@example.com" } } }

      before { create(:user, email: "user@example.com") }

      response "202", "accepted, whether or not the account exists" do
        run_test! "enqueues the reset email" do
          expect(response.body).to be_empty
        end
      end

      response "400", "missing or invalid parameter" do
        schema "$ref" => "#/components/schemas/Error"

        let(:body) { { password_reset: "user@example.com" } }

        run_test! "names the parameter" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "bad_request", "message" => "Missing or invalid parameter: password_reset", "fields" => nil
          )
        end
      end

      response "403", "Origin not allowed" do
        schema "$ref" => "#/components/schemas/Error"

        let(:Origin) { "https://evil.example" }

        run_test! "sends nothing" do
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

    patch "Set a new password with a reset token" do
      tags "Auth"
      operationId "resetPassword"
      description "Sets the password and deletes every session of the user. The token is checked before the password. " \
        "Rate limited to 10 requests per 3 minutes per client. Must send an allowed Origin header."
      consumes "application/json"
      produces "application/json"
      security []
      parameter name: :Origin, in: :header, required: false, schema: { type: :string },
        description: "Set by the browser; must be in ALLOWED_ORIGINS, or the request gets 403"
      parameter name: :body, in: :body, required: true,
        schema: { "$ref" => "#/components/schemas/PasswordResetUpdate" }

      let(:Origin) { "http://localhost:3001" }
      let(:user) { create(:user, email: "user@example.com") }
      let(:token) { user.password_reset_token }
      let(:body) { { password_reset: { token:, password: "brand-new-password" } } }

      response "204", "password set, every session deleted" do
        before { create(:session, user:) }

        run_test! "logs the user out everywhere" do
          expect(user.sessions).to be_empty
          expect(User.find_by_credentials(email: "user@example.com", password: "brand-new-password")).to eq(user)
        end
      end

      response "400", "missing or invalid parameter" do
        schema "$ref" => "#/components/schemas/Error"

        let(:body) { { password_reset: { token: 123, password: "brand-new-password" } } }

        run_test! "names the parameter" do
          expect(response.parsed_body.dig("error", "message")).to eq("Missing or invalid parameter: token")
        end
      end

      response "403", "Origin not allowed" do
        schema "$ref" => "#/components/schemas/Error"

        let(:Origin) { "https://evil.example" }

        run_test! "keeps the password" do
          expect(user.reload.authenticate("correct-horse-battery")).to eq(user)
        end
      end

      response "422", "invalid or expired token (invalid_token), or invalid password (validation_failed)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:token) { "tampered" }

        run_test! "returns invalid_token" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "invalid_token", "message" => "This link is invalid or has expired", "fields" => nil
          )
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

  describe "POST /api/password_reset" do
    let!(:user) { create(:user, email: "user@example.com") }

    def request_reset(email)
      post "/api/password_reset", params: { password_reset: { email: } }, headers: origin_header, as: :json
    end

    it "emails a known address, in any case and spacing" do
      expect { request_reset(" USER@Example.com ") }
        .to have_enqueued_mail(PasswordsMailer, :reset).with(params: { user: }, args: [])
    end

    it "responds to an unknown address exactly as to a known one, and sends nothing" do
      request_reset("user@example.com")
      known = [ response.status, response.body, response.headers["Cache-Control"] ]

      expect { request_reset("unknown@example.com") }.not_to have_enqueued_mail
      expect([ response.status, response.body, response.headers["Cache-Control"] ]).to eq(known)
      expect(known).to eq([ 202, "", "no-store" ])
    end

    [ nil, "" ].each do |email|
      it "accepts #{email.inspect} and sends nothing" do
        expect { request_reset(email) }.not_to have_enqueued_mail
        expect(response).to have_http_status(:accepted)
      end
    end

    it "keeps the token out of the job arguments" do
      request_reset("user@example.com")

      expect(ActiveJob::Base.queue_adapter.enqueued_jobs.sole[:args].to_s).not_to match(/reset-password|token=/)
    end

    it "forbids storing an error" do
      post "/api/password_reset", params: "{}", headers: origin_header.merge("Content-Type" => "application/json")

      expect(response).to have_http_status(:bad_request)
      expect(response.headers["Cache-Control"]).to eq("no-store")
    end
  end

  describe "PATCH /api/password_reset" do
    let!(:user) { create(:user, email: "user@example.com") }

    def reset(token:, password: "brand-new-password", headers: origin_header)
      patch "/api/password_reset", params: { password_reset: { token:, password: } }, headers:, as: :json
    end

    it "ends the session of the device making the request too" do
      user_session = create(:session, user:)

      reset(token: user.password_reset_token, headers: origin_header.merge("Cookie" => "session_id=#{user_session.token}"))

      expect(response).to have_http_status(:no_content)
      expect(response.headers["Cache-Control"]).to eq("no-store")
      get "/api/me", headers: { "Cookie" => "session_id=#{user_session.token}" }
      expect(response).to have_http_status(:unauthorized)
    end

    it "rejects the old password and the used token afterwards" do
      token = user.password_reset_token
      reset(token:)

      post "/api/session", params: { session: { email: "user@example.com", password: "correct-horse-battery" } },
        headers: origin_header, as: :json
      expect(response).to have_http_status(:unauthorized)

      reset(token:, password: "another-new-password")
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_token")
    end

    it "rejects an expired token" do
      token = user.password_reset_token
      travel User::RESET_TOKEN_LIFETIME + 1.second

      reset(token:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_token")
    end

    it "checks the token before the password" do
      reset(token: "tampered", password: "short")

      expect(response.parsed_body.dig("error", "code")).to eq("invalid_token")
    end

    it "rejects a missing token as invalid" do
      patch "/api/password_reset", params: { password_reset: { password: "brand-new-password" } },
        headers: origin_header, as: :json

      expect(response.parsed_body.dig("error", "code")).to eq("invalid_token")
    end

    it "responds with 422 validation_failed on password to a short password" do
      reset(token: user.password_reset_token, password: "short")

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["error"]).to include(
        "code" => "validation_failed", "fields" => { "password" => [ "is too short (minimum is 12 characters)" ] }
      )
      expect(response.headers["Cache-Control"]).to eq("no-store")
    end

    it "responds with 422 validation_failed on password to an empty password" do
      reset(token: user.password_reset_token, password: "")

      expect(response.parsed_body["error"]).to include("code" => "validation_failed", "fields" => { "password" => [ "can't be blank" ] })
    end

    [ 123, true, [ "a" ], { a: 1 }, "brand-new\0password" ].each do |value|
      it "responds with 400 when password is #{value.inspect}" do
        reset(token: user.password_reset_token, password: value)

        expect(response).to have_http_status(:bad_request)
        expect(response.parsed_body.dig("error", "message")).to eq("Missing or invalid parameter: password")
      end
    end
  end

  describe "rate limits" do
    let(:store) { ActiveSupport::Cache::MemoryStore.new }
    let(:rate_limit_keys) { [] }

    before do
      allow(Rails.cache).to receive(:increment) do |cache_key, *args, **options|
        rate_limit_keys << cache_key
        store.increment(cache_key, *args, **options)
      end
    end

    def request_reset(email, from: "203.0.113.7")
      post "/api/password_reset", params: { password_reset: { email: } },
        headers: origin_header.merge("REMOTE_ADDR" => from), as: :json
    end

    def reset(from: "203.0.113.7")
      patch "/api/password_reset", params: { password_reset: { token: "x", password: "brand-new-password" } },
        headers: origin_header.merge("REMOTE_ADDR" => from), as: :json
    end

    describe "requesting emails per client" do
      before { 10.times { |n| request_reset("user#{n}@example.com") } }

      it "allows 10 requests per 3 minutes, then rejects the 11th" do
        expect(response).to have_http_status(:accepted)
        expect(Rails.cache).to have_received(:increment).with(%r{:create:}, 1, expires_in: 3.minutes).exactly(10).times

        request_reset("user10@example.com")
        expect(response).to have_http_status(:too_many_requests)
        expect(response.headers["Cache-Control"]).to eq("no-store")
      end

      it "doesn't count toward setting a password" do
        reset

        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    describe "requesting emails per address" do
      let!(:user) { create(:user, email: "user@example.com") }

      before { 3.times { |n| request_reset("user@example.com", from: "203.0.113.#{n}") } }

      it "allows 3 an hour from different clients, then rejects the 4th without sending" do
        expect(Rails.cache).to have_received(:increment).with(/:email:/, 1, expires_in: 1.hour).exactly(3).times

        expect { request_reset(" USER@Example.com ", from: "198.51.100.1") }.not_to have_enqueued_mail
        expect(response).to have_http_status(:too_many_requests)
      end

      it "still sends one to a device that logged into the account before" do
        cookies[:device_id] = known_device_cookie(user)

        expect { request_reset("user@example.com", from: "198.51.100.1") }.to have_enqueued_mail(PasswordsMailer, :reset)
        expect(response).to have_http_status(:accepted)
      end

      it "counts other addresses separately" do
        request_reset("other@example.com", from: "198.51.100.1")

        expect(response).to have_http_status(:accepted)
      end

      it "doesn't put the email address or IP in the keys" do
        expect(rate_limit_keys.uniq).to all(match(%r{\Arate-limit:api/password_resets:(create|email):\h{64}\z}))
      end
    end

    describe "setting a password" do
      before { 10.times { reset } }

      it "allows 10 requests per 3 minutes, then rejects the 11th" do
        expect(response).to have_http_status(:unprocessable_content)

        reset
        expect(response).to have_http_status(:too_many_requests)
      end

      it "doesn't count toward requesting emails" do
        request_reset("user@example.com")

        expect(response).to have_http_status(:accepted)
      end
    end
  end
end
