require "rails_helper"

RSpec.describe "Redirects", type: :request do
  describe "GET /:code" do
    subject(:perform_request) { get "/#{code}", headers: }

    let(:headers) { {} }
    let(:code) { link.code }
    let!(:link) { create(:link, code: "MyLink", destination_url: "https://example.com/page?q=1") }

    shared_examples "a not found page" do
      before { perform_request }

      it "returns 404" do
        expect(response).to have_http_status(:not_found)
      end

      it "renders HTML" do
        expect(response.media_type).to eq("text/html")
      end

      it "explains that the link was not found" do
        expect(response.body).to include("Link not found")
      end

      it "shows the brand logo" do
        logo = response.parsed_body.at_css("header .logo")

        expect([ logo.css("svg path").size, logo.text.strip ]).to eq([ 2, "cellow" ])
      end

      it "loads no external assets" do
        expect(response.body).not_to match(/(?:src|href)=["'](?!data:)|url\(|@import/)
      end

      it "sets no cookie" do
        expect(response.headers).not_to include("Set-Cookie")
      end
    end

    context "when the link is live" do
      let(:queries) { [] }

      it "returns 302" do
        perform_request

        expect(response).to have_http_status(:found)
      end

      it "redirects to the destination" do
        perform_request

        expect(response).to redirect_to("https://example.com/page?q=1")
      end

      it "forbids caching" do
        perform_request

        expect(response.headers["Cache-Control"]).to eq("no-store")
      end

      it "sets no cookie" do
        perform_request

        expect(response.headers).not_to include("Set-Cookie")
      end

      it "runs a single SELECT on links" do
        record_query = ->(event) { queries << event.payload[:sql] unless event.payload[:name] == "SCHEMA" }

        ActiveSupport::Notifications.subscribed(record_query, "sql.active_record") { perform_request }

        expect(queries).to contain_exactly(match(/\ASELECT .* FROM "links"/))
      end

      it "leaves the link unchanged" do
        expect { perform_request }.not_to change { link.reload.attributes }
      end
    end

    context "when the code has a different case" do
      let(:code) { link.code.upcase }

      it_behaves_like "a not found page"
    end

    context "when the code doesn't exist" do
      let(:code) { "missing" }

      it_behaves_like "a not found page"
    end

    context "when the client asks for JSON and the code doesn't exist" do
      let(:code) { "missing" }
      let(:headers) { { "Accept" => "application/json" } }

      it_behaves_like "a not found page"
    end

    context "when the link is deleted" do
      let!(:link) { create(:link, :deleted) }

      it_behaves_like "a not found page"
    end

    context "when the link is disabled" do
      let!(:link) { create(:link, :disabled) }

      it_behaves_like "a not found page"
    end
  end

  describe "routing", type: :routing do
    %w[/up /api/health].each do |path|
      it "keeps #{path} on the health check" do
        expect(get: path).to route_to("health#show")
      end
    end

    it "defines the code route last" do
      last_route = Rails.application.routes.routes.reject(&:internal).last

      expect(last_route.defaults).to include(controller: "redirects", action: "show")
    end

    [ "abc", "a_B-9", "a" * 30 ].each do |code|
      it "routes the code #{code.inspect}" do
        expect(get: "/#{code}").to route_to("redirects#show", code:)
      end
    end

    [ "/ab", "/#{"a" * 31}", "/abc.json", "/abc/def" ].each do |path|
      it "does not route #{path}" do
        expect(get: path).not_to be_routable
      end
    end
  end
end
