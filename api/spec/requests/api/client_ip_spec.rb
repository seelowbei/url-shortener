require "rails_helper"

RSpec.describe "API client IP", type: :request do
  let(:store) { ActiveSupport::Cache::MemoryStore.new }
  let(:rate_limit_keys) { [] }
  let(:proxy_ip) { "198.51.100.1" }
  let(:visitor_ip) { "203.0.113.7" }
  let(:configured_token) { "test-proxy-token" }
  let(:sent_token) { configured_token }

  before do
    allow(Rails.configuration.x).to receive(:api_proxy_token).and_return(configured_token)
    allow(Rails.cache).to receive(:increment) do |key, *args, **options|
      rate_limit_keys << key
      store.increment(key, *args, **options)
    end
  end

  def post_link(from:, client_ip: nil, token: nil, headers: {})
    headers = { "Origin" => "http://localhost:3001", "X-Client-Ip" => client_ip, "X-Proxy-Token" => token }.compact.merge(headers)
    post "/api/links",
      params: { link: { url: "https://example.com/page" } },
      headers: headers.merge("REMOTE_ADDR" => from),
      as: :json
  end

  def rate_limit_key_for(**request)
    post_link(**request)
    rate_limit_keys.last
  end

  shared_examples "counts the request against" do |description, ip_name|
    it description do
      key = rate_limit_key_for(from: proxy_ip, client_ip: forwarded_ip, token: sent_token)

      expect(key).to eq(rate_limit_key_for(from: public_send(ip_name)))
      expect(response).to have_http_status(:created)
    end
  end

  context "with the right token" do
    [ "203.0.113.7", "2001:db8::7", "::ffff:203.0.113.7" ].each do |ip|
      context "and the client IP #{ip}" do
        let(:forwarded_ip) { ip }
        let(:visitor_ip) { ip }

        include_examples "counts the request against", "uses the client IP", :visitor_ip
      end
    end

    [
      nil, "", " ", "junk", "10.0.0.0/8", "2001:db8::/32", "999.1.1.1", "203.0.113.7, 203.0.113.8",
      "203.0.113.7:8080", "[2001:db8::7]", " 203.0.113.7", "203.0.113.7\t"
    ].each do |value|
      context "and the client IP #{value.inspect}" do
        let(:forwarded_ip) { value }

        include_examples "counts the request against", "falls back to the connecting IP", :proxy_ip
      end
    end
  end

  context "with an untrusted request" do
    let(:forwarded_ip) { visitor_ip }

    [ nil, "", "wrong", "test-proxy-token-and-more", "test-proxy" ].each do |token|
      context "with the token #{token.inspect}" do
        let(:sent_token) { token }

        include_examples "counts the request against", "ignores the client IP", :proxy_ip
      end
    end

    [ nil, "", " " ].each do |configured|
      context "when the configured token is #{configured.inspect}" do
        let(:configured_token) { configured }

        [ nil, "", " ", "test-proxy-token" ].each do |token|
          context "and the request sends #{token.inspect}" do
            let(:sent_token) { token }

            include_examples "counts the request against", "ignores the client IP", :proxy_ip
          end
        end
      end
    end
  end

  describe "behind kamal-proxy" do
    let(:kamal_proxy_ip) { "172.18.0.2" }

    def key_for_direct_request(headers)
      rate_limit_key_for(from: kamal_proxy_ip, headers: { "X-Forwarded-For" => visitor_ip }.merge(headers))
    end

    it "ignores a Forwarded header sent by the client" do
      expect(key_for_direct_request("Forwarded" => "for=192.0.2.9")).to eq(key_for_direct_request({}))
    end

    it "ignores a Client-Ip header sent by the client" do
      expect(key_for_direct_request("Client-Ip" => "192.0.2.9")).to eq(key_for_direct_request({}))
      expect(response).to have_http_status(:created)
    end

    it "tells visitors apart by X-Forwarded-For" do
      expect(key_for_direct_request({})).not_to eq(rate_limit_key_for(from: kamal_proxy_ip, headers: { "X-Forwarded-For" => "203.0.113.8" }))
    end
  end

  describe "rate limit" do
    before { 10.times { post_link(from: proxy_ip, client_ip: visitor_ip, token: sent_token) } }

    it "limits a visitor behind the web proxy" do
      post_link(from: proxy_ip, client_ip: visitor_ip, token: sent_token)

      expect(response).to have_http_status(:too_many_requests)
    end

    it "limits a visitor whichever proxy address they arrive from" do
      post_link(from: "198.51.100.2", client_ip: visitor_ip, token: sent_token)

      expect(response).to have_http_status(:too_many_requests)
    end

    it "counts another visitor behind the same proxy separately" do
      post_link(from: proxy_ip, client_ip: "203.0.113.8", token: sent_token)

      expect(response).to have_http_status(:created)
    end
  end

  describe "IPv6 networks" do
    it "counts every address in one /64 as one client" do
      expect(rate_limit_key_for(from: "2001:db8:1:2::7")).to eq(rate_limit_key_for(from: "2001:db8:1:2:ffff:1:2:3"))
    end

    it "counts different /64 networks separately" do
      expect(rate_limit_key_for(from: "2001:db8:1:2::7")).not_to eq(rate_limit_key_for(from: "2001:db8:1:3::7"))
    end

    it "counts an IPv4-mapped address as the IPv4 address" do
      expect(rate_limit_key_for(from: "::ffff:203.0.113.7")).to eq(rate_limit_key_for(from: "203.0.113.7"))
    end

    it "keeps IPv4 addresses apart" do
      expect(rate_limit_key_for(from: "203.0.113.7")).not_to eq(rate_limit_key_for(from: "203.0.113.8"))
    end
  end
end
