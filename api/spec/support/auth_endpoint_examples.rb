RSpec.shared_examples "a credentials endpoint" do |path, key|
  let(:valid_body) { { key => { email: "user@example.com", password: "correct-horse-battery" } } }
  let(:json_headers) { { "Origin" => "http://localhost:3001", "Content-Type" => "application/json" } }

  def error
    response.parsed_body.fetch("error")
  end

  describe "malformed parameters" do
    {
      "a number" => 123_456_789_012, "a boolean" => true, "an array" => [ "a" ], "an object" => { a: 1 },
      "a null byte" => "correct-horse\0battery"
    }.each do |description, value|
      %i[email password].each do |field|
        it "responds with 400 when #{field} is #{description}" do
          post path, params: { key => valid_body[key].merge(field => value) }, headers: json_headers, as: :json

          expect(response).to have_http_status(:bad_request)
          expect(error).to eq(
            "code" => "bad_request", "message" => "Missing or invalid parameter: #{field}", "fields" => nil
          )
        end
      end
    end

    [ "x", [ "x" ], nil, {} ].each do |value|
      it "responds with 400 when #{key} is #{value.inspect}" do
        post path, params: { key => value }, headers: json_headers, as: :json

        expect(response).to have_http_status(:bad_request)
        expect(error["message"]).to eq("Missing or invalid parameter: #{key}")
      end
    end

    {
      "malformed JSON" => "{",
      "invalid UTF-8" => "{\"#{key}\":{\"email\":\"a\xFF@example.com\",\"password\":\"aaaaaaaaaaaa\"}}".b,
      "a lone surrogate" => "{\"#{key}\":{\"email\":\"a\\ud800@example.com\",\"password\":\"aaaaaaaaaaaa\"}}"
    }.each do |description, body|
      it "responds with 400 to #{description}" do
        post path, params: body, headers: json_headers

        expect(response).to have_http_status(:bad_request)
        expect(error).to eq("code" => "bad_request", "message" => "Malformed request body", "fields" => nil)
      end
    end

    it "responds with 400 to a form body with invalid UTF-8" do
      post path, params: "#{key}[email]=%FF",
        headers: json_headers.merge("Content-Type" => "application/x-www-form-urlencoded")

      expect(response).to have_http_status(:bad_request)
      expect(error["code"]).to eq("bad_request")
    end
  end

  describe "caching" do
    it "forbids storing a success" do
      post path, params: valid_body, headers: json_headers, as: :json

      expect(response.headers["Cache-Control"]).to eq("no-store")
    end

    it "forbids storing an error" do
      post path, params: "{}", headers: json_headers

      expect(response).to have_http_status(:bad_request)
      expect(response.headers["Cache-Control"]).to eq("no-store")
    end
  end

  describe "rate limit" do
    let(:store) { ActiveSupport::Cache::MemoryStore.new }
    let(:rate_limit_keys) { [] }

    def post_empty(to: endpoint, from: "203.0.113.7")
      post to, params: "{}", headers: json_headers.merge("REMOTE_ADDR" => from)
    end

    let(:endpoint) { path }

    before do
      allow(Rails.cache).to receive(:increment) do |cache_key, *args, **options|
        rate_limit_keys << cache_key
        store.increment(cache_key, *args, **options)
      end
      10.times { post_empty }
    end

    it "allows 10 requests" do
      expect(response).to have_http_status(:bad_request)
    end

    it "rejects the 11th request, even with valid parameters" do
      post path, params: valid_body, headers: json_headers.merge("REMOTE_ADDR" => "203.0.113.7"), as: :json

      expect(response).to have_http_status(:too_many_requests)
      expect(error["code"]).to eq("rate_limited")
      expect(session_cookie_line).to be_nil
    end

    it "counts requests per 3 minutes" do
      expect(Rails.cache).to have_received(:increment).with(anything, 1, expires_in: 3.minutes).exactly(10).times
    end

    it "counts other clients separately" do
      post_empty(from: "203.0.113.8")

      expect(response).to have_http_status(:bad_request)
    end

    (%w[/api/registrations /api/session /api/links] - [ path ]).each do |other_path|
      it "counts #{other_path} separately" do
        post_empty(to: other_path)

        expect(response).to have_http_status(:bad_request)
      end
    end

    it "doesn't put the IP in the key" do
      expect(rate_limit_keys.uniq).to contain_exactly(match(%r{\Arate-limit:api/(sessions|registrations):\h{64}\z}))
    end
  end

  describe "the session cookie" do
    subject(:attributes) do
      session_cookie_line.split("; ").drop(1).to_h do |attribute|
        name, value = attribute.split("=", 2)
        [ name.downcase, value ]
      end
    end

    let(:cookie_request) { -> { post path, params: valid_body, headers: json_headers, as: :json } }

    it "is HttpOnly, SameSite=Lax, for every path, without a Domain, and not Secure outside production" do
      cookie_request.call

      expect(attributes.keys).to contain_exactly("path", "expires", "httponly", "samesite")
      expect(attributes).to include("path" => "/", "samesite" => match(/\Alax\z/i))
    end

    it "expires with the session" do
      cookie_request.call

      expect(Time.httpdate(attributes["expires"])).to eq(Session.sole.expires_at.floor)
    end

    context "with the production cookie name" do
      before do
        allow(Rails.configuration.x).to receive(:session_cookie).and_return("__Host-session_id")
        https!
        cookie_request.call
      end

      let(:host_cookie_line) do
        Array(response.headers["Set-Cookie"]).flat_map { |value| value.split("\n") }
          .find { |line| line.start_with?("__Host-session_id=") }
      end

      it "meets the __Host- prefix rules: Secure, Path=/ and no Domain" do
        attributes = host_cookie_line.split("; ").drop(1).map { |attribute| attribute.split("=").first.downcase }

        expect(attributes).to include("secure", "path", "httponly")
        expect(attributes).not_to include("domain")
        expect(host_cookie_line).to include("path=/;")
        expect(session_cookie_line).to be_nil
      end

      it "authenticates with that cookie" do
        get "/api/me"

        expect(response).to have_http_status(:ok)
      end
    end

    it "holds a random token whose digest is all the database keeps" do
      cookie_request.call

      token = CGI.unescape(cookies[:session_id])
      expect(token).to match(/\A[A-Za-z0-9_-]{43}\z/)
      expect(Session.sole.token_digest).to eq(Digest::SHA256.hexdigest(token))
    end
  end
end
