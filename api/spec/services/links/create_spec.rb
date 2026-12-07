require "rails_helper"
require "support/safe_browsing"

RSpec.describe Links::Create do
  include SafeBrowsingHelpers

  describe ".call" do
    subject(:result) { described_class.call(url:, user:, custom_alias:) }

    let(:url) { "https://example.com/page" }
    let(:user) { nil }
    let(:custom_alias) { nil }
    let(:link) { result.value }

    [ nil, "", " " ].each do |blank|
      context "with the alias #{blank.inspect}" do
        let(:custom_alias) { blank }

        it { is_expected.to be_success }

        it "saves the link under a generated code" do
          expect(link).to be_persisted
          expect(link).to have_attributes(code: match(/\A[A-Za-z0-9]{7}\z/), custom_alias: false)
        end
      end
    end

    it "leaves the link anonymous" do
      expect(link.user_id).to be_nil
    end

    it "never turns analytics on for an anonymous link" do
      link = described_class.call(url:, user: nil, analytics_enabled: true).value

      expect(link.reload.analytics_enabled).to be(false)
    end

    it "can be called without an alias" do
      expect(described_class.call(url:, user:)).to be_success
    end

    context "with a user" do
      let(:user) { create(:user) }

      it "saves the link under a generated code for the user" do
        expect(link).to be_persisted
        expect(link.reload).to have_attributes(user:, custom_alias: false, analytics_enabled: false)
      end

      it "turns analytics on when asked" do
        link = described_class.call(url:, user:, analytics_enabled: true).value

        expect(link.reload.analytics_enabled).to be(true)
      end

      context "and an alias" do
        let(:custom_alias) { "my-docs" }

        it "saves the link under the alias for the user" do
          expect(link).to be_persisted
          expect(link.reload).to have_attributes(user:, code: "my-docs", custom_alias: true)
        end
      end
    end

    context "when the URL has surrounding whitespace" do
      let(:url) { "  https://example.com/page  " }

      it "strips it" do
        expect(link.destination_url).to eq("https://example.com/page")
      end
    end

    context "with Safe Browsing configured" do
      around { |example| with_safe_browsing_key { example.run } }

      it "saves a clean URL as scanned" do
        stub_safe_browsing

        expect(link.reload.scan_status).to eq("clean")
      end

      it "fails with unsafe_url on a match and saves nothing" do
        stub_safe_browsing(url => "MALWARE")

        expect(result.error).to eq(:unsafe_url)
        expect(link).not_to be_persisted
      end

      it "saves the link as pending and enqueues a scan when the lookup fails" do
        stub_safe_browsing_timeout

        expect { result }.to have_enqueued_job(ScanLinkJob)
        expect(link.reload.scan_status).to eq("pending")
      end
    end

    context "when the URL is invalid" do
      let(:url) { "ftp://example.com" }

      it "fails with the unsaved link" do
        expect(result).to have_attributes(error: :invalid)
        expect(link).not_to be_persisted
        expect(link.errors).to include(:destination_url)
      end
    end

    context "with an alias" do
      let(:custom_alias) { "my-docs" }

      it "saves the link under the alias" do
        expect(link).to be_persisted
        expect(link).to have_attributes(code: "my-docs", custom_alias: true, user_id: nil)
      end

      context "when the URL is invalid" do
        let(:url) { "ftp://example.com" }

        it "fails with the unsaved link" do
          expect(result).to have_attributes(error: :invalid)
          expect(link).not_to be_persisted
        end
      end

      %i[live deleted].each do |state|
        context "when a #{state} link has the alias" do
          before { create(:link, *(:deleted if state == :deleted), code: "my-docs") }

          it "fails with :alias_taken" do
            expect(result).to have_attributes(error: :alias_taken)
            expect(link.errors).to be_of_kind(:code, :taken)
          end

          it "keeps the enclosing transaction usable" do
            Link.transaction do
              result

              expect(Link.count).to eq(1)
            end
          end
        end
      end

      context "when a link has the alias in another case" do
        before { create(:link, code: "MY-DOCS") }

        it "saves the link" do
          expect(link).to be_persisted
          expect(link.code).to eq("my-docs")
        end
      end

      context "when another unique constraint is violated" do
        before do
          link_with_taken_id = build(:link, id: create(:link).id)
          allow(Link).to receive(:new).and_return(link_with_taken_id)
        end

        it "raises" do
          expect { result }.to raise_error(ActiveRecord::RecordNotUnique)
        end
      end
    end

    context "when the alias is reserved" do
      let(:custom_alias) { "Admin" }

      it "fails with :invalid" do
        expect(result).to have_attributes(error: :invalid)
        expect(link.errors).to be_of_kind(:code, :reserved)
      end
    end
  end
end
