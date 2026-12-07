require "rails_helper"
require "support/safe_browsing"

RSpec.describe ScanLinkJob do
  include SafeBrowsingHelpers

  subject(:perform) { described_class.perform_now(link.id) }

  let(:link) { create(:link, destination_url: "https://example.com/page", created_at: 1.minute.ago, updated_at: 1.minute.ago) }

  around { |example| with_safe_browsing_key { example.run } }

  it "marks a clean link as scanned" do
    stub_safe_browsing

    perform

    expect(link.reload).to have_attributes(scan_status: "clean", last_scanned_at: be_present)
  end

  it "flags a match" do
    stub_safe_browsing("https://example.com/page" => "MALWARE")

    perform

    expect(link.reload).to have_attributes(scan_status: "flagged", flagged_at: be_present, flag_reason: "MALWARE")
  end

  it "skips a link that is no longer pending" do
    link.update!(scan_status: "clean", last_scanned_at: 1.day.ago)

    perform

    expect(a_request(:post, SafeBrowsingHelpers::SAFE_BROWSING_URL)).not_to have_been_made
  end

  it "skips a deleted link" do
    link.soft_delete!

    perform

    expect(a_request(:post, SafeBrowsingHelpers::SAFE_BROWSING_URL)).not_to have_been_made
  end

  it "does nothing without an API key" do
    with_safe_browsing_key(nil) { perform }

    expect(a_request(:post, SafeBrowsingHelpers::SAFE_BROWSING_URL)).not_to have_been_made
  end

  it "doesn't overwrite a destination edited during the lookup" do
    stub_safe_browsing("https://example.com/page" => "MALWARE")
    allow(UrlSafety::SafeBrowsingClient).to receive(:new).and_wrap_original do |original|
      original.call.tap { link.update!(destination_url: "https://example.org/new") }
    end

    perform

    expect(link.reload).to have_attributes(destination_url: "https://example.org/new", scan_status: "pending")
  end

  it "retries later when Safe Browsing is unavailable" do
    stub_safe_browsing_timeout

    expect { perform }.to have_enqueued_job(described_class).with(link.id)
    expect(link.reload.scan_status).to eq("pending")
  end

  it "gives up after 8 attempts and leaves the link for the nightly rescan" do
    stub_safe_browsing_timeout
    job = described_class.new(link.id)
    job.exception_executions = { "[UrlSafety::Unavailable]" => 7 }

    expect { job.perform_now }.not_to have_enqueued_job(described_class)
    expect(link.reload.scan_status).to eq("pending")
  end
end
