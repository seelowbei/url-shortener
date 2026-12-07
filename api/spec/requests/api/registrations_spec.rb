require "swagger_helper"
require "support/session_cookies"
require "support/auth_endpoint_examples"

RSpec.describe "Registrations API", type: :request do
  include ActiveSupport::Testing::TimeHelpers
  include SessionCookies

  path "/api/registrations" do
    post "Sign up" do
      tags "Auth"
      operationId "signUp"
      description "Creates the user, logs them in and sets the session_id cookie. " \
        "Rate limited to 10 requests per 3 minutes per client. Must send an allowed Origin header."
      consumes "application/json"
      produces "application/json"
      security []
      parameter name: :Origin, in: :header, required: false, schema: { type: :string },
        description: "Set by the browser; must be in ALLOWED_ORIGINS, or the request gets 403"
      parameter name: :body, in: :body, required: true, schema: { "$ref" => "#/components/schemas/UserCreate" }

      let(:Origin) { "http://localhost:3001" }
      let(:body) { { user: { email: " User@Example.com ", password: "correct-horse-battery" } } }

      response "201", "signed up and logged in" do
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
            "code" => "bad_request", "message" => "Missing or invalid parameter: user", "fields" => nil
          )
        end
      end

      response "403", "Origin not allowed" do
        schema "$ref" => "#/components/schemas/Error"

        let(:Origin) { "https://evil.example" }

        run_test! "creates nothing" do
          expect(response.parsed_body.dig("error", "code")).to eq("invalid_origin")
          expect(User.count).to eq(0)
        end
      end

      response "422", "invalid email address or password" do
        schema "$ref" => "#/components/schemas/Error"

        let(:body) { { user: { email: "user", password: "short" } } }

        run_test! "returns the errors by field" do
          expect(response.parsed_body["error"]).to eq(
            "code" => "validation_failed",
            "message" => "Validation failed",
            "fields" => {
              "email" => [ "is invalid" ],
              "password" => [ "is too short (minimum is 12 characters)" ]
            }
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

  it_behaves_like "a credentials endpoint", "/api/registrations", :user

  describe "POST /api/registrations" do
    subject(:sign_up) { post "/api/registrations", params: { user: }, headers:, as: :json }

    let(:user) { { email: "user@example.com", password: "correct-horse-battery" } }
    let(:headers) { { "Origin" => "http://localhost:3001" } }

    it "creates the user and a session" do
      expect { sign_up }.to change(User, :count).by(1).and change(Session, :count).by(1)
      expect(Session.sole.user).to eq(User.sole)
    end

    it "records when the user agreed to the terms and privacy policy" do
      freeze_time

      sign_up

      expect(User.sole.legal_accepted_at).to eq(Time.current)
    end

    it "doesn't take the agreement time from the client" do
      post "/api/registrations", params: { user: user.merge(legal_accepted_at: 1.year.ago) }, headers:, as: :json

      expect(User.sole.legal_accepted_at).to be_within(1.minute).of(Time.current)
    end

    it "enqueues one welcome email to the new address" do
      expect { sign_up }.to have_enqueued_mail(UserMailer, :welcome)
        .with(params: { user: have_attributes(email: "user@example.com") }, args: []).once
    end

    it "enqueues no welcome email when the sign-up fails" do
      expect {
        post "/api/registrations", params: { user: user.except(:password) }, headers:, as: :json
      }.not_to have_enqueued_mail
    end

    it "doesn't expose the password or its digest" do
      sign_up

      expect(response.parsed_body.keys).to eq(%w[email has_password tracked_links_limit])
      expect(response.body).not_to match(/digest|\$2a/)
    end

    it "ignores attributes other than the credentials" do
      post "/api/registrations", params: { user: user.merge(password_digest: "x", id: 1) }, headers:, as: :json

      expect(User.sole.authenticate("correct-horse-battery")).to be_truthy
    end

    it "responds with 422 when the password is missing" do
      post "/api/registrations", params: { user: user.except(:password) }, headers:, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "fields")).to eq("password" => [ "can't be blank" ])
    end

    it "responds with 422 when the password is longer than 72 bytes" do
      post "/api/registrations", params: { user: user.merge(password: "a" * 73) }, headers:, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "fields")).to eq("password" => [ "is too long" ])
    end

    context "when the email address is taken" do
      before { create(:user, email: "USER@example.com") }

      it "responds with 422 and sets no cookie" do
        expect { sign_up }.not_to change(Session, :count)
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.dig("error", "fields")).to eq("email" => [ "has already been taken" ])
        expect(session_cookie_line).to be_nil
      end

      context "when a concurrent sign-up wins the race" do
        before do
          allow_any_instance_of(ActiveRecord::Validations::UniquenessValidator).to receive(:validate_each)
        end

        it "responds with the same 422" do
          sign_up

          expect(response).to have_http_status(:unprocessable_content)
          expect(response.parsed_body["error"]).to eq(
            "code" => "validation_failed", "message" => "Validation failed",
            "fields" => { "email" => [ "has already been taken" ] }
          )
        end
      end
    end

    [ "x\xFF".b, "x\0" ].each do |user_agent|
      it "signs up a client with the user agent #{user_agent.inspect}" do
        post "/api/registrations", params: { user: }, headers: headers.merge("User-Agent" => user_agent), as: :json

        expect(response).to have_http_status(:created)
        expect(Session.sole.user_agent).to eq("x")
      end
    end
  end
end
