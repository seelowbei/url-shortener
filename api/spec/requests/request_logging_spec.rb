require "rails_helper"

RSpec.describe "Request logging", type: :request do
  let(:log) { StringIO.new }
  let(:sink) { ActiveSupport::Logger.new(log) }
  let(:remote_addr) { "198.51.100.23" }
  let(:forwarded_for) { "203.0.113.45" }

  around do |example|
    Rails.logger.broadcast_to(sink)
    example.run
  ensure
    Rails.logger.stop_broadcasting_to(sink)
  end

  def post_link(headers = {})
    post "/api/links",
      params: { link: { url: "https://example.com/page" } },
      headers: { "Origin" => "http://localhost:3001", "REMOTE_ADDR" => remote_addr, "X-Forwarded-For" => forwarded_for }.merge(headers),
      as: :json
  end

  it "logs the request without the client IPs" do
    post_link

    expect(log.string).to include('Started POST "/api/links"')
    expect(log.string).not_to include(remote_addr, forwarded_for)
  end

  it "serves a request with conflicting IP headers without logging them" do
    post_link("Client-Ip" => "192.0.2.67")

    expect(response).to have_http_status(:created)
    expect(log.string).not_to include(remote_addr, forwarded_for, "192.0.2.67")
  end
end
