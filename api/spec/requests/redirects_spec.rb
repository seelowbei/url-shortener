require "rails_helper"

RSpec.describe "Redirects", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  describe "GET /:code" do
    subject(:perform_request) { get "/#{code}", headers: }

    let(:headers) { {} }
    let(:code) { link.code }
    let!(:link) do
      create(:link, user: create(:user), analytics_enabled: true, code: "MyLink", destination_url: "https://example.com/page?q=1")
    end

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
        expect(response.body).not_to match(/<(?!a\s)[^>]*\b(?:src|href)=["'](?!data:)|url\(|@import/)
      end

      it "links the logo and the button to the web app" do
        links = response.parsed_body.css("a").map { |a| a["href"] }

        expect(links).to eq([ "#{Rails.configuration.x.app_origin}/" ] * 2)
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

      context "with a browser visitor" do
        let(:browser_agent) { "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36" }
        let(:headers) { { "User-Agent" => browser_agent, "Referer" => "https://news.example.org/thread" } }

        it "enqueues ClickJob with the click's details" do
          freeze_time do
            expect { perform_request }.to have_enqueued_job(ClickJob).with(
              link_id: link.id, link_code: "MyLink", occurred_at: Time.current,
              ip: "127.0.0.1", user_agent: browser_agent, referrer: "https://news.example.org/thread"
            )
          end
        end

        it "still runs a single SELECT on links" do
          record_query = ->(event) { queries << event.payload[:sql] unless event.payload[:name] == "SCHEMA" }

          ActiveSupport::Notifications.subscribed(record_query, "sql.active_record") { perform_request }

          expect(queries).to contain_exactly(match(/\ASELECT .* FROM "links"/))
        end

        context "when the user agent is oversized and not UTF-8" do
          let(:headers) { { "User-Agent" => "#{browser_agent} \xFF#{"x" * 3000}".b } }

          it "redirects" do
            perform_request

            expect(response).to have_http_status(:found)
          end

          it "enqueues a valid, capped user agent" do
            perform_request

            user_agent = ActiveJob::Base.queue_adapter.enqueued_jobs.sole[:args].sole["user_agent"]
            expect([ user_agent.valid_encoding?, user_agent.bytesize <= 1024 ]).to eq([ true, true ])
          end
        end
      end

      context "with a bot" do
        let(:headers) { { "User-Agent" => "Slackbot-LinkExpanding 1.0 (+https://api.slack.com/robots)" } }

        it "redirects" do
          perform_request

          expect(response).to redirect_to("https://example.com/page?q=1")
        end

        it "does not count the click" do
          expect { perform_request }.not_to have_enqueued_job(ClickJob)
        end
      end

      context "when the link's analytics is off" do
        let!(:link) do
          create(:link, user: create(:user), analytics_enabled: false, code: "MyLink", destination_url: "https://example.com/page?q=1")
        end
        let(:headers) { { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36" } }

        it "redirects without tracking the click" do
          expect { perform_request }.not_to have_enqueued_job(ClickJob)
          expect(response).to redirect_to("https://example.com/page?q=1")
        end
      end

      context "when the link is anonymous" do
        let!(:link) { create(:link, user: nil, code: "MyLink", destination_url: "https://example.com/page?q=1") }
        let(:headers) { { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36" } }

        it "redirects" do
          perform_request

          expect(response).to redirect_to("https://example.com/page?q=1")
        end

        it "does not track the click" do
          expect { perform_request }.not_to have_enqueued_job(ClickJob)
        end

        it "leaves clicks_count at zero" do
          perform_request

          expect(link.reload.clicks_count).to eq(0)
        end
      end
    end

    context "when the link is missing" do
      let(:code) { "missing" }
      let(:headers) { { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36" } }

      it "does not count a click" do
        expect { perform_request }.not_to have_enqueued_job(ClickJob)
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

    context "when an anonymous link is 7 days old" do
      let!(:link) { create(:link, created_at: 7.days.ago) }

      it_behaves_like "a not found page"
    end

    context "when an anonymous link is almost 7 days old" do
      let!(:link) { create(:link, created_at: 7.days.ago + 1.minute) }

      it "redirects" do
        perform_request

        expect(response).to redirect_to("https://example.com/page")
      end
    end

    context "when an account's link is older than 7 days" do
      let!(:link) { create(:link, user: create(:user), created_at: 30.days.ago) }

      it "redirects" do
        perform_request

        expect(response).to redirect_to("https://example.com/page")
      end
    end

    context "when the link is flagged" do
      let!(:link) do
        create(:link, code: "MyLink", destination_url: "https://example.com/page?q=1&r=<2>",
          scan_status: "flagged", flagged_at: Time.current, flag_reason: "MALWARE")
      end
      let(:headers) { { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36" } }
      let(:page) { response.parsed_body }

      before { perform_request }

      it "renders the warning page with 200 instead of redirecting" do
        expect([ response.status, response.media_type, page.at_css("h1").text ]).to eq([ 200, "text/html", "This link may be unsafe" ])
      end

      it "links to the destination to continue anyway, without a referrer" do
        continue = page.at_css("a.continue")

        expect([ continue.text, continue["href"], continue["rel"] ]).to eq(
          [ "Continue anyway", "https://example.com/page?q=1&r=<2>", "noopener noreferrer nofollow" ]
        )
      end

      it "escapes the destination" do
        expect(response.body).not_to include("<2>")
      end

      it "credits Google's advisory" do
        advisory = page.at_css(".advisory a")

        expect([ advisory.text, advisory["href"] ]).to eq([ "Advisory provided by Google", "https://developers.google.com/safe-browsing/v4/advisory" ])
      end

      it "forbids caching and sets no cookie" do
        expect(response.headers["Cache-Control"]).to eq("no-store")
        expect(response.headers).not_to include("Set-Cookie")
      end

      it "loads no external assets" do
        expect(response.body).not_to match(/src=["'](?!data:)|url\(|@import/)
      end

      it "doesn't count a click" do
        expect(enqueued_jobs).to be_empty
      end

      it "runs a single SELECT on links" do
        queries = []
        record_query = ->(event) { queries << event.payload[:sql] unless event.payload[:name] == "SCHEMA" }

        ActiveSupport::Notifications.subscribed(record_query, "sql.active_record") { get "/MyLink" }

        expect(queries).to contain_exactly(match(/\ASELECT .* FROM "links"/))
      end
    end

    context "when the link is flagged and disabled" do
      let!(:link) { create(:link, :disabled, scan_status: "flagged", flagged_at: Time.current) }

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
