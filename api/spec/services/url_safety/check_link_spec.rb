require "rails_helper"
require "support/safe_browsing"

RSpec.describe UrlSafety::CheckLink do
  include SafeBrowsingHelpers

  subject(:result) { described_class.call(link) }

  let(:link) { Link.new(destination_url: "https://example.com/page") }

  around { |example| with_safe_browsing_key { example.run } }

  it "marks a clean URL as scanned" do
    stub_safe_browsing

    expect(result).to be_success
    expect(link).to have_attributes(scan_status: "clean", last_scanned_at: be_present)
  end

  it "fails with unsafe_url and a destination error on a match" do
    stub_safe_browsing("https://example.com/page" => "MALWARE")

    expect(result.error).to eq(:unsafe_url)
    expect(link.errors.to_hash).to eq(destination_url: [ "is flagged as unsafe by Google Safe Browsing" ])
    expect(link).to have_attributes(scan_status: "flagged", flag_reason: "MALWARE")
  end

  it "fails open and leaves the link pending when the lookup fails" do
    stub_safe_browsing_timeout

    expect(result).to be_success
    expect(link.scan_status).to eq("pending")
  end

  it "skips an invalid URL" do
    link.destination_url = "ftp://example.com"

    expect(result).to be_success
    expect(a_request(:post, SafeBrowsingHelpers::SAFE_BROWSING_URL)).not_to have_been_made
  end

  it "skips the lookup without an API key" do
    with_safe_browsing_key(nil) do
      expect(result).to be_success
      expect(link.scan_status).to eq("pending")
    end
  end
end
