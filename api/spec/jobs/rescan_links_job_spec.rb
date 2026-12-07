require "rails_helper"
require "support/safe_browsing"

RSpec.describe RescanLinksJob do
  include SafeBrowsingHelpers

  subject(:perform) { described_class.perform_now }

  let(:old) { 2.weeks.ago }
  let!(:stale_clean) { create(:link, destination_url: "https://good.example/", scan_status: "clean", last_scanned_at: old, updated_at: old) }
  let!(:stale_bad) { create(:link, destination_url: "https://bad.example/", scan_status: "clean", last_scanned_at: old, updated_at: old) }
  let!(:flagged) do
    create(:link, destination_url: "https://fixed.example/", scan_status: "flagged", flagged_at: old, flag_reason: "MALWARE",
      last_scanned_at: old, updated_at: old)
  end
  let!(:never_scanned) { create(:link, destination_url: "https://new.example/", updated_at: old) }
  let!(:recent) { create(:link, destination_url: "https://recent.example/", scan_status: "clean", last_scanned_at: 1.day.ago) }

  around { |example| with_safe_browsing_key { example.run } }

  it "flags matches and marks the rest clean, clearing old flags" do
    stub_safe_browsing("https://bad.example/" => "SOCIAL_ENGINEERING")

    perform

    expect(stale_bad.reload).to have_attributes(scan_status: "flagged", flag_reason: "SOCIAL_ENGINEERING")
    expect([ stale_clean, flagged, never_scanned ].map { |link| link.reload.scan_status }).to all(eq("clean"))
  end

  it "skips links scanned in the last 7 days" do
    stub_safe_browsing

    expect { perform }.not_to(change { recent.reload.last_scanned_at })
  end

  it "makes one lookup per batch of 500" do
    stub_const("#{described_class}::BATCH_SIZE", 3)
    stub_safe_browsing

    perform

    expect(a_request(:post, SafeBrowsingHelpers::SAFE_BROWSING_URL)).to have_been_made.twice
  end

  it "sends each batch's URLs in one request" do
    stub_safe_browsing

    perform

    expect(
      a_request(:post, SafeBrowsingHelpers::SAFE_BROWSING_URL).with do |request|
        JSON.parse(request.body).dig("threatInfo", "threatEntries").pluck("url").sort ==
          %w[https://bad.example/ https://fixed.example/ https://good.example/ https://new.example/]
      end
    ).to have_been_made.once
  end

  it "retries later when Safe Browsing fails, keeping the batches already scanned" do
    stub_const("#{described_class}::BATCH_SIZE", 2)
    stub_safe_browsing.then.to_timeout

    expect { perform }.to have_enqueued_job(described_class)
    expect(Link.needs_rescan).to contain_exactly(flagged, never_scanned)
  end

  it "does nothing without an API key" do
    with_safe_browsing_key(nil) { perform }

    expect(a_request(:post, SafeBrowsingHelpers::SAFE_BROWSING_URL)).not_to have_been_made
  end
end
