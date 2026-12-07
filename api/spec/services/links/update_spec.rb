require "rails_helper"
require "support/safe_browsing"

RSpec.describe Links::Update do
  include SafeBrowsingHelpers

  subject(:result) { described_class.call(link, attributes) }

  let(:link) do
    create(:link, scan_status: "clean", last_scanned_at: 1.day.ago, destination_url: "https://example.com/page")
  end

  context "with a new destination URL" do
    let(:attributes) { { destination_url: "https://example.org/new" } }

    it "saves it and marks the link for a new scan" do
      expect(result).to be_success
      expect(link.reload).to have_attributes(
        destination_url: "https://example.org/new", scan_status: "pending", last_scanned_at: nil
      )
    end
  end

  context "with a new destination URL and Safe Browsing configured" do
    let(:attributes) { { destination_url: "https://example.org/new" } }

    around { |example| with_safe_browsing_key { example.run } }

    it "saves a clean URL as scanned" do
      stub_safe_browsing

      expect(result).to be_success
      expect(link.reload).to have_attributes(destination_url: "https://example.org/new", scan_status: "clean")
    end

    it "fails with unsafe_url on a match and saves nothing" do
      stub_safe_browsing("https://example.org/new" => "MALWARE")

      expect(result.error).to eq(:unsafe_url)
      expect(link.reload).to have_attributes(destination_url: "https://example.com/page", scan_status: "clean")
    end

    it "saves the URL as pending and enqueues a scan when the lookup fails" do
      stub_safe_browsing_timeout

      expect { result }.to have_enqueued_job(ScanLinkJob).with(link.id)
      expect(link.reload.scan_status).to eq("pending")
    end
  end

  context "with the same destination URL" do
    let(:attributes) { { destination_url: " https://example.com/page " } }

    it "keeps the scan result" do
      expect(result).to be_success
      expect(link.reload.scan_status).to eq("clean")
    end
  end

  context "with an invalid destination URL" do
    let(:attributes) { { destination_url: "ftp://example.com" } }

    it "fails with the errors and saves nothing" do
      expect(result.error).to eq(:invalid)
      expect(result.value.errors[:destination_url]).to be_present
      expect(link.reload.destination_url).to eq("https://example.com/page")
    end
  end

  context "when disabling and hiding stats" do
    let(:attributes) { { disabled: true, stats_public: false } }

    it "saves both" do
      expect(result).to be_success
      expect(link.reload).to have_attributes(stats_public: false, status: "disabled")
    end
  end
end
