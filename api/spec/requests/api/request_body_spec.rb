require "rails_helper"

RSpec.describe "API request bodies", type: :request do
  let(:headers) { { "Origin" => "http://localhost:3001" } }

  before { create(:user, email: "user@example.com") }

  {
    "a form" => "application/x-www-form-urlencoded",
    "plain text" => "text/plain",
    "no content type" => nil
  }.each do |description, content_type|
    it "rejects #{description} body on a state-changing request" do
      post "/api/session", params: "session[email]=user@example.com&session[password]=correct-horse-battery",
        headers: headers.merge("CONTENT_TYPE" => content_type).compact

      expect(response).to have_http_status(:unsupported_media_type)
      expect(response.parsed_body["error"]).to eq(
        "code" => "unsupported_media_type", "message" => "Send the request body as application/json", "fields" => nil
      )
      expect(Session.count).to eq(0)
    end
  end

  it "rejects a multipart form" do
    post "/api/session", params: { session: { email: "user@example.com", password: "correct-horse-battery" } },
      headers: headers.merge("CONTENT_TYPE" => "multipart/form-data")

    expect(response).to have_http_status(:unsupported_media_type)
    expect(Session.count).to eq(0)
  end

  it "accepts a JSON body" do
    post "/api/session", params: { session: { email: "user@example.com", password: "correct-horse-battery" } },
      headers:, as: :json

    expect(response).to have_http_status(:created)
  end

  it "accepts a JSON body with a charset" do
    post "/api/session", params: { session: { email: "user@example.com", password: "correct-horse-battery" } }.to_json,
      headers: headers.merge("CONTENT_TYPE" => "application/json; charset=utf-8")

    expect(response).to have_http_status(:created)
  end

  it "accepts a state-changing request without a body" do
    delete "/api/session", headers: headers

    expect(response).to have_http_status(:unauthorized)
  end

  it "checks the Origin first" do
    post "/api/session", params: "a=b", headers: { "Origin" => "https://evil.example", "CONTENT_TYPE" => "text/plain" }

    expect(response).to have_http_status(:forbidden)
  end
end
