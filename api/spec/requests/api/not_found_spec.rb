require "rails_helper"
require "support/session_cookies"

RSpec.describe "Unknown API paths", type: :request do
  include SessionCookies

  let(:not_found_error) { { "code" => "not_found", "message" => "Not found", "fields" => nil } }

  %w[/api /api/ /api/nope /api/links/my-docs/nope /api/nope.json /api/nope.png].each do |path|
    it "answers GET #{path} with the JSON 404" do
      get path

      expect(response).to have_http_status(:not_found)
      expect(response.media_type).to eq("application/json")
      expect(response.parsed_body["error"]).to eq(not_found_error)
    end
  end

  it "answers an unrouted method on a known path with the JSON 404" do
    post "/api/me", headers: { "Origin" => "http://localhost:3001" }

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body["error"]).to eq(not_found_error)
  end

  it "answers 404 rather than 403 or 415 without an Origin or a JSON body" do
    post "/api/nope", params: "a=b", headers: { "CONTENT_TYPE" => "text/plain" }

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body["error"]).to eq(not_found_error)
  end

  it "answers 404 rather than 401 when logged out" do
    delete "/api/links"

    expect(response).to have_http_status(:not_found)
  end

  it "answers 404 when logged in" do
    sign_in_as(create(:session))

    get "/api/nope"

    expect(response).to have_http_status(:not_found)
  end

  it "leaves known routes alone" do
    get "/api/health"

    expect(response).to have_http_status(:ok)
  end
end
