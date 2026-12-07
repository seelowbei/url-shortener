require "swagger_helper"
require "support/session_cookies"

RSpec.describe "Google sessions API", type: :request do
  include SessionCookies
  include ActiveSupport::Testing::TimeHelpers

  let(:identity) { Google::IdTokenVerifier::Identity.new(uid: "google-sub", email: "user@example.com") }
  let(:verification) { Result.success(identity) }

  before do
    allow(Rails.configuration.x).to receive(:google_client_id).and_return("client-id")
    allow(Google::IdTokenVerifier).to receive(:call).and_return(verification)
  end

  path "/api/auth/google" do
    post "Log in or sign up with Google" do
      tags "Auth"
      operationId "logInWithGoogle"
      description "Verifies a Google ID token, then logs in the user with that Google account, links it to the " \
        "account with the same email address when Google owns that address (Gmail or a matching Google Workspace " \
        "domain), removing its password and ending its sessions, or creates a user. " \
        "Starts a new session and sets the session_id cookie like a password login. Returns 404 when Google login " \
        "is off. Rate limited to 10 requests per 3 minutes per client. Must send an allowed Origin header."
      consumes "application/json"
      produces "application/json"
      security []
      parameter name: :Origin, in: :header, required: false, schema: { type: :string },
        description: "Set by the browser; must be in ALLOWED_ORIGINS, or the request gets 403"
      parameter name: :body, in: :body, required: true, schema: { "$ref" => "#/components/schemas/GoogleSessionCreate" }

      let(:Origin) { "http://localhost:3001" }
      let(:body) { { google: { credential: "id-token" } } }

      response "201", "logged in" do
        schema "$ref" => "#/components/schemas/GoogleSession"

        run_test! "returns the user and starts a session" do
          expect(response.parsed_body).to eq("email" => "user@example.com", "has_password" => false, "password_removed" => false, "tracked_links_limit" => 3)
          expect(Session.sole.user.google_uid).to eq("google-sub")
          expect(Google::IdTokenVerifier).to have_received(:call).with("id-token")
        end
      end

      response "400", "missing or invalid parameter" do
        schema "$ref" => "#/components/schemas/Error"

        let(:body) { { google: { credential: 123 } } }

        run_test! "names the parameter" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "bad_request", "message" => "Missing or invalid parameter: credential", "fields" => nil
          )
        end
      end

      response "401", "invalid, expired or unverified Google ID token (invalid_google_credential)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:verification) { Result.failure(:invalid_credential) }

        run_test! "returns invalid_google_credential" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "invalid_google_credential", "message" => "Google login failed, try again", "fields" => nil
          )
          expect(session_cookie_line).to be_nil
        end
      end

      response "409", "an account with this email address exists and Google doesn't own the address (google_account_exists)" do
        schema "$ref" => "#/components/schemas/Error"

        before { create(:user, email: "user@example.com") }

        run_test! "returns google_account_exists and starts no session" do
          expect(response.parsed_body.dig("error", "code")).to eq("google_account_exists")
          expect(Session.count).to eq(0)
        end
      end

      response "403", "Origin not allowed" do
        schema "$ref" => "#/components/schemas/Error"

        let(:Origin) { "https://evil.example" }

        run_test! "verifies nothing" do
          expect(response.parsed_body.dig("error", "code")).to eq("invalid_origin")
          expect(Google::IdTokenVerifier).not_to have_received(:call)
        end
      end

      response "404", "Google login is off" do
        schema "$ref" => "#/components/schemas/Error"

        before { allow(Rails.configuration.x).to receive(:google_client_id).and_return(nil) }

        run_test! "returns not_found" do
          expect(response.parsed_body.dig("error", "code")).to eq("not_found")
          expect(Google::IdTokenVerifier).not_to have_received(:call)
        end
      end

      response "429", "rate limited" do
        schema "$ref" => "#/components/schemas/Error"

        before { allow(Rails.cache).to receive(:increment).and_return(11) }

        run_test! "returns rate_limited" do
          expect(response.parsed_body.dig("error", "code")).to eq("rate_limited")
        end
      end

      response "503", "Google's signing keys couldn't be fetched (google_unavailable)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:verification) { Result.failure(:unavailable) }

        run_test! "returns google_unavailable" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "google_unavailable", "message" => "Google login is unavailable right now, try again later",
            "fields" => nil
          )
        end
      end
    end
  end

  describe "POST /api/auth/google" do
    let(:headers) { { "Origin" => "http://localhost:3001" } }

    def log_in_with_google(body: { google: { credential: "id-token" } }, from: "203.0.113.7")
      post "/api/auth/google", params: body, headers: headers.merge("REMOTE_ADDR" => from), as: :json
    end

    it "creates a new user and enqueues the welcome email" do
      expect { log_in_with_google }.to change(User, :count).by(1).and have_enqueued_mail(UserMailer, :welcome)

      expect(User.sole).to have_attributes(email: "user@example.com", google_uid: "google-sub", password_digest: nil)
      expect(Session.sole.user).to eq(User.sole)
      expect(cookies[:session_id]).to be_present
    end

    it "logs in a returning user by Google account ID" do
      user = create(:user, email: "old@example.com", google_uid: "google-sub", password: nil)

      expect { log_in_with_google }.not_to have_enqueued_mail

      expect(response.parsed_body).to eq("email" => "old@example.com", "has_password" => false, "password_removed" => false, "tracked_links_limit" => 3)
      expect(Session.sole.user).to eq(user)
    end

    it "records the agreement when the sign-up page sends legal_accepted" do
      user = create(:user, google_uid: "google-sub", password: nil, legal_accepted_at: 1.week.ago)
      freeze_time

      log_in_with_google(body: { google: { credential: "id-token", legal_accepted: true } })

      expect(user.reload.legal_accepted_at).to eq(Time.current)
    end

    it "records no agreement from the login page" do
      log_in_with_google

      expect(User.sole.legal_accepted_at).to be_nil
    end

    it "ignores a legal_accepted that isn't true" do
      log_in_with_google(body: { google: { credential: "id-token", legal_accepted: "true" } })

      expect(User.sole.legal_accepted_at).to be_nil
    end

    it "links a Gmail password account, removes its password and ends its other sessions" do
      allow(Google::IdTokenVerifier).to receive(:call).and_return(
        Result.success(Google::IdTokenVerifier::Identity.new(uid: "google-sub", email: "user@gmail.com"))
      )
      user = create(:user, email: "user@gmail.com")
      other_session = create(:session, user:)

      log_in_with_google

      expect(response).to have_http_status(:created)
      expect(response.parsed_body).to eq("email" => "user@gmail.com", "has_password" => false, "password_removed" => true, "tracked_links_limit" => 3)
      expect(user.reload).to have_attributes(google_uid: "google-sub", password_digest: nil)
      expect(Session.all).to contain_exactly(have_attributes(user:))
      expect(Session).not_to exist(other_session.id)
    end

    it "starts a new session even with a cookie from an existing one" do
      user = create(:user, email: "old@example.com", google_uid: "google-sub", password: nil)
      existing = create(:session, user:)
      sign_in_as(existing)

      expect { log_in_with_google }.to change(Session, :count).by(1)
      expect(cookies[:session_id]).not_to eq(existing.token)
    end

    it "doesn't expose the Google account ID" do
      log_in_with_google

      expect(response.body).not_to include("google-sub")
    end

    it "forbids storing the response" do
      log_in_with_google

      expect(response.headers["Cache-Control"]).to eq("no-store")
    end

    it "forbids storing an error" do
      allow(Google::IdTokenVerifier).to receive(:call).and_return(Result.failure(:invalid_credential))

      log_in_with_google

      expect(response).to have_http_status(:unauthorized)
      expect(response.headers["Cache-Control"]).to eq("no-store")
    end

    it "forbids storing the 404 when Google login is off" do
      allow(Rails.configuration.x).to receive(:google_client_id).and_return(nil)

      log_in_with_google

      expect(response).to have_http_status(:not_found)
      expect(response.headers["Cache-Control"]).to eq("no-store")
    end

    {
      "a number" => [ 123, "credential" ], "a boolean" => [ true, "credential" ], "a null byte" => [ "a\0b", "credential" ],
      "an array" => [ [ "a" ], "google" ], "an object" => [ { a: 1 }, "google" ], "missing" => [ nil, "google" ]
    }.each do |description, (credential, param)|
      it "responds with 400 when the credential is #{description}" do
        log_in_with_google(body: { google: { credential: }.compact })

        expect(response).to have_http_status(:bad_request)
        expect(response.parsed_body.dig("error", "message")).to eq("Missing or invalid parameter: #{param}")
        expect(Google::IdTokenVerifier).not_to have_received(:call)
      end
    end

    [ "x", [ "x" ], nil, {} ].each do |value|
      it "responds with 400 when google is #{value.inspect}" do
        log_in_with_google(body: { google: value })

        expect(response).to have_http_status(:bad_request)
        expect(response.parsed_body.dig("error", "message")).to eq("Missing or invalid parameter: google")
      end
    end

    describe "rate limit" do
      let(:store) { ActiveSupport::Cache::MemoryStore.new }
      let(:rate_limit_keys) { [] }

      before do
        allow(Rails.cache).to receive(:increment) do |cache_key, *args, **options|
          rate_limit_keys << cache_key
          store.increment(cache_key, *args, **options)
        end
        10.times { log_in_with_google }
      end

      it "allows 10 requests per 3 minutes" do
        expect(response).to have_http_status(:created)
        expect(Rails.cache).to have_received(:increment).with(anything, 1, expires_in: 3.minutes).exactly(10).times
      end

      it "rejects the 11th request" do
        log_in_with_google

        expect(response).to have_http_status(:too_many_requests)
        expect(Session.count).to eq(10)
      end

      it "counts other clients separately" do
        log_in_with_google(from: "203.0.113.8")

        expect(response).to have_http_status(:created)
      end

      it "doesn't share the password login counter" do
        post "/api/session", params: "{}", headers: headers.merge("Content-Type" => "application/json", "REMOTE_ADDR" => "203.0.113.7")

        expect(response).to have_http_status(:bad_request)
      end

      it "doesn't put the IP in the key" do
        expect(rate_limit_keys.uniq).to contain_exactly(match(%r{\Arate-limit:api/google_sessions:\h{64}\z}))
      end
    end
  end
end
