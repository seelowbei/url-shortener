require "rails_helper"

RSpec.describe Api::BaseController, type: :controller do
  controller(described_class) do
    allow_unauthenticated_access

    def index
      head :ok
    end

    def create
      head :created
    end

    def update
      head :ok
    end

    def destroy
      head :no_content
    end
  end

  let(:origin) { "http://localhost:3001" }

  before { request.headers["Origin"] = origin }

  def json_error
    response.parsed_body.fetch("error")
  end

  describe "Origin check" do
    let(:state_changing_requests) do
      {
        post: -> { post :create },
        patch: -> { patch :update, params: { id: 1 } },
        put: -> { put :update, params: { id: 1 } },
        delete: -> { delete :destroy, params: { id: 1 } }
      }
    end

    %i[post patch put delete].each do |verb|
      context "with a #{verb.upcase} request" do
        before { state_changing_requests.fetch(verb).call }

        it "accepts an allowed origin" do
          expect(response).to be_successful
        end

        [ "https://evil.example", nil ].each do |rejected_origin|
          context "from #{rejected_origin.inspect}" do
            let(:origin) { rejected_origin }

            it "responds with 403" do
              expect(response).to have_http_status(:forbidden)
              expect(json_error).to eq(
                "code" => "invalid_origin", "message" => "Origin not allowed", "fields" => nil
              )
            end
          end
        end
      end
    end

    context "with a GET request without an Origin" do
      let(:origin) { nil }

      it "accepts it" do
        get :index

        expect(response).to have_http_status(:ok)
      end
    end

    context "with several allowed origins" do
      before do
        allow(Rails.configuration.x).to receive(:allowed_origins)
          .and_return([ "https://console.cellow.space", "https://web-*-team.vercel.app" ])
      end

      %w[https://console.cellow.space https://web-abc123-team.vercel.app].each do |allowed|
        it "accepts #{allowed}" do
          request.headers["Origin"] = allowed
          post :create

          expect(response).to have_http_status(:created)
        end
      end

      %w[
        http://console.cellow.space https://console.cellow.space.evil.example
        https://consoleXcellow.space https://web-a.b-team.vercel.app https://webXteam.vercel.app
      ].each do |rejected|
        it "rejects #{rejected}" do
          request.headers["Origin"] = rejected
          post :create

          expect(response).to have_http_status(:forbidden)
        end
      end
    end
  end

  describe "the staging origins" do
    let(:staging_config) { YAML.load_file(Rails.root.join("config/deploy.staging.yml")) }
    let(:staging_origins) { staging_config.dig("env", "clear", "ALLOWED_ORIGINS").split(",") }

    before do
      allow(Rails.configuration.x).to receive(:allowed_origins).and_return(staging_origins)
      post :create
    end

    %w[
      https://console-staging.cellow.space
      https://url-shortener-git-claude-links-creat-bc981f-seelowbeis-projects.vercel.app
      https://url-shortener-abc123-seelowbeis-projects.vercel.app
    ].each do |allowed|
      context "with #{allowed}" do
        let(:origin) { allowed }

        it "accepts it" do
          expect(response).to have_http_status(:created)
        end
      end
    end

    %w[
      https://url-shortener-abc123-seelowbeis-projects.vercel.app.evil.example
      https://evil-url-shortener-abc123-seelowbeis-projects.vercel.app
      https://evil.url-shortener-abc123-seelowbeis-projects.vercel.app
      https://url-shortener-abc.123-seelowbeis-projects.vercel.app
      https://url-shortener-abc123-seelowbeis-projects.evil.vercel.app
      https://url-shortener-abc123-other-projects.vercel.app
      https://url-shortener--seelowbeis-projects.vercel.app
      https://url-shortener-abc123-seelowbeis-projects.vercel.app:8443
      http://url-shortener-abc123-seelowbeis-projects.vercel.app
      https://console.cellow.space
    ].each do |rejected|
      context "with #{rejected}" do
        let(:origin) { rejected }

        it "rejects it" do
          expect(response).to have_http_status(:forbidden)
        end
      end
    end
  end

  describe "the production origins" do
    let(:production_config) { YAML.load_file(Rails.root.join("config/deploy.production.yml")) }

    it "are the console only" do
      expect(production_config.dig("env", "clear", "ALLOWED_ORIGINS")).to eq("https://console.cellow.space")
    end
  end

  describe "error responses" do
    before { allow(controller).to receive(:index).and_raise(error) }

    context "when a record is not found" do
      let(:error) { ActiveRecord::RecordNotFound }

      it "responds with 404" do
        get :index

        expect(response).to have_http_status(:not_found)
        expect(json_error).to eq("code" => "not_found", "message" => "Not found", "fields" => nil)
      end
    end

    context "when a record is invalid" do
      let(:error) { ActiveRecord::RecordInvalid.new(build(:link, code: "x", destination_url: "ftp://a").tap(&:validate)) }

      it "responds with 422 and the errors under the API's field names" do
        get :index

        expect(response).to have_http_status(:unprocessable_content)
        expect(json_error).to eq(
          "code" => "validation_failed",
          "message" => "Validation failed",
          "fields" => { "alias" => [ "is invalid" ], "url" => [ "must be an http or https URL with a host" ] }
        )
      end
    end

    context "when a parameter is missing" do
      let(:error) { ActionController::ParameterMissing.new(:link) }

      it "responds with 400" do
        get :index

        expect(response).to have_http_status(:bad_request)
        expect(json_error).to eq(
          "code" => "bad_request", "message" => "Missing or invalid parameter: link", "fields" => nil
        )
      end
    end

    context "when the rate limit is exceeded" do
      let(:error) { ActionController::TooManyRequests }

      it "responds with 429" do
        get :index

        expect(response).to have_http_status(:too_many_requests)
        expect(json_error).to eq(
          "code" => "rate_limited", "message" => "Too many requests, try again later", "fields" => nil
        )
      end
    end

    context "when an unexpected error is raised" do
      let(:error) { RuntimeError.new("boom") }

      before do
        allow(Sentry).to receive(:capture_exception)
        get :index
      end

      it "responds with 500 and a generic message" do
        expect(response).to have_http_status(:internal_server_error)
        expect(json_error).to eq("code" => "internal_error", "message" => "Something went wrong", "fields" => nil)
      end

      it "reports the error to Sentry" do
        expect(Sentry).to have_received(:capture_exception).with(error)
      end
    end
  end

  describe "an unknown Result error" do
    controller(described_class) do
      allow_unauthenticated_access

      def index
        render_failure(Result.failure(:unknown))
      end
    end

    it "responds with 500" do
      get :index

      expect(response).to have_http_status(:internal_server_error)
    end
  end
end
