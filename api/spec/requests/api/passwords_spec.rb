require "swagger_helper"
require "support/session_cookies"

RSpec.describe "Passwords API", type: :request do
  include SessionCookies

  let(:user) { create(:user, email: "user@example.com") }
  let(:user_session) { create(:session, user:) }
  let(:origin_header) { { "Origin" => "http://localhost:3001" } }

  path "/api/me/password" do
    patch "Change the password" do
      tags "Auth"
      operationId "changePassword"
      description "Checks the current password, then sets the new one, deletes every other session of the user and " \
        "emails a notice. The current session stays. Rate limited to 10 requests an hour per user. " \
        "Must send an allowed Origin header."
      consumes "application/json"
      produces "application/json"
      security [ session_cookie: [] ]
      parameter name: :Origin, in: :header, required: false, schema: { type: :string },
        description: "Set by the browser; must be in ALLOWED_ORIGINS, or the request gets 403"
      parameter name: :body, in: :body, required: true, schema: { "$ref" => "#/components/schemas/PasswordChange" }

      let(:Origin) { "http://localhost:3001" }
      let(:body) { { password_change: { current_password: "correct-horse-battery", password: "brand-new-password" } } }

      before { sign_in_as(user_session) }

      response "204", "password changed, other sessions deleted" do
        run_test! "keeps the current session" do
          expect(Session).to exist(user_session.id)
          expect(response.headers["Cache-Control"]).to eq("no-store")
        end
      end

      response "400", "missing or invalid parameter" do
        schema "$ref" => "#/components/schemas/Error"

        let(:body) { { password_change: { current_password: 123, password: "brand-new-password" } } }

        run_test! "names the parameter" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "bad_request", "message" => "Missing or invalid parameter: current_password", "fields" => nil
          )
        end
      end

      response "401", "missing, invalid or expired session (unauthenticated)" do
        schema "$ref" => "#/components/schemas/Error"

        before { cookies[:session_id] = "junk" }

        run_test! "changes nothing" do
          expect(response.parsed_body.dig("error", "code")).to eq("unauthenticated")
          expect(user.reload.authenticate("correct-horse-battery")).to eq(user)
        end
      end

      response "403", "Origin not allowed (invalid_origin)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:Origin) { "https://evil.example" }

        run_test! "changes nothing" do
          expect(response.parsed_body.dig("error", "code")).to eq("invalid_origin")
          expect(user.reload.authenticate("correct-horse-battery")).to eq(user)
        end
      end

      response "422", "wrong current password (confirmation_failed), or invalid new password (validation_failed)" do
        schema "$ref" => "#/components/schemas/Error"

        let(:body) { { password_change: { current_password: "wrong-password-123", password: "brand-new-password" } } }

        run_test! "returns confirmation_failed" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "confirmation_failed", "message" => "Wrong password or Google account", "fields" => nil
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

  describe "PATCH /api/me/password" do
    def change_password(current_password: "correct-horse-battery", password: "brand-new-password", headers: origin_header)
      patch "/api/me/password", params: { password_change: { current_password:, password: } }, headers:, as: :json
    end

    before { sign_in_as(user_session) }

    it "logs out other devices, keeps this one and accepts only the new password" do
      other_session = create(:session, user:)

      expect { change_password }.to have_enqueued_mail(PasswordsMailer, :changed).once

      get "/api/me"
      expect(response).to have_http_status(:ok)
      get "/api/me", headers: { "Cookie" => "session_id=#{other_session.token}" }
      expect(response).to have_http_status(:unauthorized)
      expect(User.find_by_credentials(email: "user@example.com", password: "brand-new-password")).to eq(user)
      expect(User.find_by_credentials(email: "user@example.com", password: "correct-horse-battery")).to be_nil
    end

    it "doesn't send the session cookie back" do
      change_password

      expect(session_cookie_line).to be_nil
    end

    it "responds with 422 validation_failed on password to a short new password" do
      change_password(password: "short")

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["error"]).to include(
        "code" => "validation_failed", "fields" => { "password" => [ "is too short (minimum is 12 characters)" ] }
      )
    end

    it "checks the Origin before the session" do
      cookies.delete(:session_id)
      change_password(headers: { "Origin" => "https://evil.example" })

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_origin")
    end

    it "responds with 400 to a missing password_change object" do
      patch "/api/me/password", params: { password_change: "x" }, headers: origin_header, as: :json

      expect(response).to have_http_status(:bad_request)
      expect(response.headers["Cache-Control"]).to eq("no-store")
    end

    describe "rate limit" do
      let(:store) { ActiveSupport::Cache::MemoryStore.new }
      let(:rate_limit_keys) { [] }

      before do
        allow(Rails.cache).to receive(:increment) do |cache_key, *args, **options|
          rate_limit_keys << cache_key
          store.increment(cache_key, *args, **options)
        end
        10.times { change_password(current_password: "wrong-password-123") }
      end

      it "allows 10 requests an hour, then rejects the 11th even with the right password" do
        expect(response).to have_http_status(:unprocessable_content)
        expect(Rails.cache).to have_received(:increment).with(anything, 1, expires_in: 1.hour).exactly(10).times

        change_password

        expect(response).to have_http_status(:too_many_requests)
        expect(user.reload.authenticate("correct-horse-battery")).to eq(user)
      end

      it "counts other users separately" do
        sign_in_as(create(:session))
        change_password(current_password: "wrong-password-123")

        expect(response).to have_http_status(:unprocessable_content)
      end

      it "doesn't share a counter with deleting the account" do
        delete "/api/me", params: { account: { password: "wrong-password-123" } }, headers: origin_header, as: :json

        expect(response).to have_http_status(:unprocessable_content)
      end

      it "keys the counter by an HMAC of the user, not the IP" do
        expect(rate_limit_keys.uniq).to contain_exactly(match(%r{\Arate-limit:api/passwords:\h{64}\z}))
      end
    end
  end
end
