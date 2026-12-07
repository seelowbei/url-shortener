require "rails_helper"

RSpec.describe Link do
  subject(:link) { build(:link) }

  it { is_expected.to be_valid }

  describe "defaults" do
    subject(:link) { create(:link).reload }

    it "matches the data model" do
      expect(link).to have_attributes(
        user_id: nil,
        custom_alias: false,
        clicks_count: 0,
        analytics_enabled: false,
        scan_status: "pending",
        disabled_at: nil,
        deleted_at: nil
      )
    end
  end

  describe "#user" do
    it "can be blank" do
      expect(create(:link, user: nil)).to be_persisted
    end

    it "can be a user" do
      user = create(:user)

      expect(create(:link, user: user).reload.user).to eq(user)
    end

    it "must exist in the database" do
      link.user_id = 0

      expect { link.save!(validate: false) }.to raise_error(ActiveRecord::InvalidForeignKey)
    end
  end

  describe "#code" do
    it "strips surrounding whitespace" do
      link.code = "  my-link "

      expect(link.code).to eq("my-link")
    end

    [ "abc", "A_b-9", "a" * 30 ].each do |code|
      it "accepts #{code.inspect}" do
        link.code = code

        expect(link).to be_valid
      end
    end

    [ nil, "", "ab", "a" * 31, "has space", "dot.dot", "slash/", "ünï" ].each do |code|
      it "rejects #{code.inspect}" do
        link.code = code

        expect(link).to be_invalid
        expect(link.errors).to include(:code)
      end
    end

    %w[api jobs dashboard Dashboard LOGIN].each do |code|
      it "rejects the reserved word #{code.inspect}" do
        link.code = code

        expect(link).to be_invalid
        expect(link.errors).to be_of_kind(:code, :reserved)
        expect(link.errors[:code]).to eq([ "is reserved" ])
      end
    end

    context "when another link has the same code" do
      before { create(:link, code: "MyLink") }

      it "violates the unique index" do
        expect { create(:link, code: "MyLink") }.to raise_error(ActiveRecord::RecordNotUnique)
      end

      it "allows the code in a different case" do
        expect(create(:link, code: "mylink")).to be_persisted
      end

      it "is only found by its exact case" do
        expect(described_class.find_by(code: "mylink")).to be_nil
      end
    end

    context "when a deleted link has the same code" do
      before { create(:link, :deleted, code: "MyLink") }

      it "violates the unique index" do
        expect { create(:link, code: "MyLink") }.to raise_error(ActiveRecord::RecordNotUnique)
      end
    end
  end

  describe "#destination_url" do
    it "strips surrounding whitespace" do
      link.destination_url = " https://example.com "

      expect(link.destination_url).to eq("https://example.com")
    end

    %w[http://example.com HTTPS://example.com https://sub.example.com/path?q=1#frag].each do |url|
      it "accepts #{url}" do
        link.destination_url = url

        expect(link).to be_valid
      end
    end

    it "requires a value" do
      link.destination_url = nil

      expect(link).to be_invalid
      expect(link.errors.details[:destination_url]).to eq([ { error: :blank } ])
    end

    [
      "ftp://example.com", "javascript:alert(1)", "mailto:a@example.com", "example.com",
      "https://", "http:/example.com", "https://exa mple.com", "https://example.com/\0path"
    ].each do |url|
      it "rejects #{url.inspect}" do
        link.destination_url = url

        expect(link).to be_invalid
        expect(link.errors[:destination_url]).to eq([ "must be an http or https URL with a host" ])
      end
    end

    %w[
      http://localhost@evil.example/ https://u:p@a.com/ https://u:@a.com/ https://:p@a.com/ https://:@a.com/
      https://u%40x@a.com/ https://u@[::1]/
    ].each do |url|
      it "rejects the username or password in #{url}" do
        link.destination_url = url

        expect(link).to be_invalid
        expect(link.errors).to be_of_kind(:destination_url, :userinfo)
        expect(link.errors[:destination_url]).to eq([ "can't contain a username or password" ])
      end
    end

    %w[
      https://a.com/@user https://a.com/u:p@x https://a.com/?e=me@x.com https://a.com?e=me@x.com
      https://a.com/#me@x.com https://@a.com/
    ].each do |url|
      it "accepts #{url}" do
        link.destination_url = url

        expect(link).to be_valid
      end
    end

    it "rejects a username in a URL with another scheme as an invalid URL" do
      link.destination_url = "ftp://u:p@a.com/"

      expect(link).to be_invalid
      expect(link.errors[:destination_url]).to eq([ "must be an http or https URL with a host" ])
    end

    %w[https://localhos%74/x https://localhost%2e/x https://ex%61mple.com/ https://[fe80::1%25en0]/].each do |url|
      it "rejects the percent sign in the host of #{url}" do
        link.destination_url = url

        expect(link).to be_invalid
        expect(link.errors[:destination_url]).to eq([ "must be an http or https URL with a host" ])
      end
    end

    %w[https://a.com/%74 https://a.com/?q=%74 https://a.com/#%74].each do |url|
      it "accepts the percent sign after the host in #{url}" do
        link.destination_url = url

        expect(link).to be_valid
      end
    end

    it "percent-encodes non-ASCII characters after the host" do
      link.destination_url = "https://a.com/é"

      expect(link).to be_valid
      expect(link.destination_url).to eq("https://a.com/%C3%A9")
    end

    it "accepts a punycode host" do
      link.destination_url = "https://xn--bcher-kva.de/é"

      expect(link).to be_valid
    end

    %w[https://é.com/ https://İ.com/ https://ｌｏｃａｌｈｏｓｔ/ https://local­host/ https://localhost。/].each do |url|
      it "rejects the non-ASCII host in #{url.inspect}" do
        link.destination_url = url

        expect(link).to be_invalid
        expect(link.errors[:destination_url]).to eq([ "must be an http or https URL with a host" ])
      end
    end

    it "rejects a username in a URL with a non-ASCII path" do
      link.destination_url = "https://u@a.com/é"

      expect(link).to be_invalid
      expect(link.errors).to be_of_kind(:destination_url, :userinfo)
    end

    [ "https://a.com/\xE9", "https://\xE9.com/", "\xE9" ].each do |url|
      it "rejects the invalid UTF-8 in #{url.inspect}" do
        link.destination_url = url

        expect(link).to be_invalid
        expect(link.errors[:destination_url]).to eq([ "must be an http or https URL with a host" ])
      end
    end

    context "with a URL of a given length" do
      let(:base_url) { "https://example.com/" }

      it "accepts 2048 characters after encoding" do
        link.destination_url = "#{base_url.ljust(2042, "a")}é"

        expect(link).to be_valid
      end

      it "rejects 2049 characters after encoding" do
        link.destination_url = "#{base_url.ljust(2043, "a")}é"

        expect(link).to be_invalid
        expect(link.errors).to be_of_kind(:destination_url, :too_long)
      end

      it "accepts 2048 characters" do
        link.destination_url = base_url.ljust(2048, "a")

        expect(link).to be_valid
      end

      it "rejects 2049 characters" do
        link.destination_url = base_url.ljust(2049, "a")

        expect(link).to be_invalid
        expect(link.errors).to be_of_kind(:destination_url, :too_long)
      end
    end

    context "when it points to the short host" do
      before { allow(Rails.configuration.x).to receive(:short_host).and_return("go.example.com") }

      %w[https://go.example.com/abc http://GO.EXAMPLE.COM:8080/abc https://go.example.com./abc].each do |url|
        it "rejects #{url}" do
          link.destination_url = url

          expect(link).to be_invalid
          expect(link.errors).to be_of_kind(:destination_url, :short_host)
        end
      end

      it "rejects the short host with a username" do
        link.destination_url = "https://u@go.example.com/abc"

        expect(link).to be_invalid
      end

      it "accepts another subdomain" do
        link.destination_url = "https://www.example.com"

        expect(link).to be_valid
      end
    end
  end

  describe ".code_taken?" do
    subject(:code_taken) { described_class.code_taken?(error) }

    let!(:existing_link) { create(:link) }
    let(:error) do
      described_class.transaction(requires_new: true) { duplicate.save! }
    rescue ActiveRecord::RecordNotUnique => error
      error
    end

    context "when the code is a duplicate" do
      let(:duplicate) { build(:link, code: existing_link.code) }

      it { is_expected.to be(true) }
    end

    context "when the id is a duplicate" do
      let(:duplicate) { build(:link, id: existing_link.id) }

      it { is_expected.to be(false) }
    end
  end

  describe ".live" do
    let!(:live_link) { create(:link) }

    before { create(:link, :deleted) }

    it "excludes deleted links" do
      expect(described_class.live).to contain_exactly(live_link)
    end
  end

  describe "#status" do
    it "is active by default" do
      expect(build(:link).status).to eq("active")
    end

    it "is disabled when disabled" do
      expect(build(:link, :disabled).status).to eq("disabled")
    end

    it "is flagged when flagged" do
      expect(build(:link, flagged_at: Time.current).status).to eq("flagged")
    end

    it "is disabled when both disabled and flagged, since a disabled link doesn't redirect at all" do
      expect(build(:link, :disabled, flagged_at: Time.current).status).to eq("disabled")
    end
  end

  describe "#disabled=" do
    include ActiveSupport::Testing::TimeHelpers

    it "sets disabled_at when true" do
      freeze_time do
        link.disabled = true

        expect(link.disabled_at).to eq(Time.current)
      end
    end

    it "keeps the first disabled_at when already disabled" do
      disabled_at = Time.utc(2026, 1, 1, 12)
      link.disabled_at = disabled_at
      link.disabled = true

      expect(link.disabled_at).to eq(disabled_at)
    end

    it "clears disabled_at when false" do
      link.disabled_at = 1.day.ago
      link.disabled = false

      expect(link.disabled_at).to be_nil
    end
  end

  describe "#reset_scan" do
    it "marks a flagged link as pending and clears the flag" do
      link.assign_attributes(
        scan_status: "flagged", flagged_at: Time.current, flag_reason: "MALWARE", last_scanned_at: Time.current
      )
      link.reset_scan

      expect(link).to have_attributes(scan_status: "pending", flagged_at: nil, flag_reason: nil, last_scanned_at: nil)
      expect(link.status).to eq("active")
    end
  end

  describe "#mark_scanned" do
    let(:scanned_at) { Time.utc(2026, 12, 1, 12) }

    it "marks a clean scan and clears any flag" do
      link.assign_attributes(scan_status: "flagged", flagged_at: 1.day.ago, flag_reason: "MALWARE")
      link.mark_scanned(nil, at: scanned_at)

      expect(link).to have_attributes(scan_status: "clean", flagged_at: nil, flag_reason: nil, last_scanned_at: scanned_at)
    end

    it "flags a match with its threat type" do
      link.mark_scanned("MALWARE", at: scanned_at)

      expect(link).to have_attributes(
        scan_status: "flagged", flagged_at: scanned_at, flag_reason: "MALWARE", last_scanned_at: scanned_at
      )
    end

    it "keeps the time a link was first flagged" do
      first_flagged_at = Time.utc(2026, 11, 1)
      link.flagged_at = first_flagged_at
      link.mark_scanned("SOCIAL_ENGINEERING", at: scanned_at)

      expect(link.flagged_at).to eq(first_flagged_at)
    end
  end

  describe ".mark_scanned" do
    let(:scanned_at) { Time.utc(2026, 12, 1, 12) }
    let(:first_flagged_at) { Time.utc(2026, 11, 1) }
    let!(:flagged) { create(:link, scan_status: "flagged", flagged_at: first_flagged_at, flag_reason: "MALWARE") }
    let!(:pending) { create(:link) }

    it "marks the matching links clean and clears their flags" do
      described_class.where(id: [ flagged.id, pending.id ]).mark_scanned(nil, at: scanned_at)

      expect([ flagged.reload, pending.reload ]).to all(
        have_attributes(scan_status: "clean", flagged_at: nil, flag_reason: nil, last_scanned_at: scanned_at)
      )
    end

    it "flags the matching links and keeps an earlier flag time" do
      described_class.where(id: [ flagged.id, pending.id ]).mark_scanned("UNWANTED_SOFTWARE", at: scanned_at)

      expect([ flagged.reload, pending.reload ].map { |link| link.slice(:scan_status, :flagged_at, :flag_reason) }).to eq([
        { "scan_status" => "flagged", "flagged_at" => first_flagged_at, "flag_reason" => "UNWANTED_SOFTWARE" },
        { "scan_status" => "flagged", "flagged_at" => scanned_at, "flag_reason" => "UNWANTED_SOFTWARE" }
      ])
    end
  end

  describe ".needs_rescan" do
    it "returns live links never scanned or last scanned over 7 days ago" do
      never = create(:link)
      stale = create(:link, scan_status: "clean", last_scanned_at: 8.days.ago)
      create(:link, scan_status: "clean", last_scanned_at: 6.days.ago)
      create(:link, :deleted)

      expect(described_class.needs_rescan).to contain_exactly(never, stale)
    end
  end

  describe "#tracks_clicks?" do
    it "tracks an account's link with analytics on" do
      expect(build(:link, user: create(:user), analytics_enabled: true).tracks_clicks?).to be(true)
    end

    it "does not track an account's link with analytics off" do
      expect(build(:link, user: create(:user)).tracks_clicks?).to be(false)
    end

    it "does not track an anonymous link" do
      expect(build(:link, user: nil, analytics_enabled: true).tracks_clicks?).to be(false)
    end
  end

  describe "#expires_at" do
    it "is 7 days after creation for an anonymous link" do
      link = create(:link)

      expect(link.expires_at).to eq(link.created_at + 7.days)
    end

    it "is nil for an account's link" do
      expect(create(:link, user: create(:user)).expires_at).to be_nil
    end
  end

  describe "#expired?" do
    it "is true once an anonymous link is 7 days old" do
      expect([ create(:link, created_at: 7.days.ago).expired?, create(:link).expired? ]).to eq([ true, false ])
    end

    it "is false for an old account's link" do
      expect(create(:link, user: create(:user), created_at: 1.year.ago).expired?).to be(false)
    end
  end

  describe ".expired" do
    it "returns live anonymous links at least 7 days old" do
      expired = create(:link, created_at: 8.days.ago)
      create(:link, created_at: 6.days.ago)
      create(:link, user: create(:user), created_at: 8.days.ago)
      create(:link, :deleted, created_at: 8.days.ago)

      expect(described_class.expired).to contain_exactly(expired)
    end
  end

  describe "tracked links limit" do
    let(:user) { create(:user) }

    before { create_list(:link, 3, user:, analytics_enabled: true) }

    it "rejects a fourth link with analytics on" do
      link = build(:link, user:, analytics_enabled: true)

      expect(link).not_to be_valid
      expect(link.tracking_limit_reached?).to be(true)
    end

    it "accepts a fourth link with analytics off" do
      expect(build(:link, user:)).to be_valid
    end

    it "lets a tracked link be saved again" do
      link = user.links.tracked.first
      link.destination_url = "https://example.org/other"

      expect(link).to be_valid
    end

    it "does not count links with analytics off or deleted links" do
      user.links.tracked.first.update!(analytics_enabled: false)
      create(:link, :deleted, user:, analytics_enabled: true)

      expect(build(:link, user:, analytics_enabled: true)).to be_valid
    end

    context "when the user is unlimited" do
      around do |example|
        original = Rails.configuration.x.unlimited_tracking_emails
        Rails.configuration.x.unlimited_tracking_emails = [ user.email ]
        example.run
      ensure
        Rails.configuration.x.unlimited_tracking_emails = original
      end

      it "accepts a fourth link with analytics on" do
        expect(build(:link, user:, analytics_enabled: true)).to be_valid
      end
    end
  end

  describe "#short_url" do
    it "joins the short URL base and the code" do
      expect(build(:link, code: "my-docs").short_url).to eq("http://localhost:3000/my-docs")
    end
  end

  describe "#soft_delete!" do
    it "sets deleted_at and keeps the row" do
      link = create(:link)
      link.soft_delete!

      expect(link.reload.deleted_at).to be_present
      expect(described_class.live).not_to include(link)
    end
  end
end
