require "rails_helper"

RSpec.describe ShortCode do
  describe ".call" do
    subject(:result) { described_class.call(link) }

    let(:link) { build(:link, code: nil) }

    it { is_expected.to be_success }

    it "saves the link with a 7-character base62 code" do
      expect(result.value).to be_persisted
      expect(result.value.code).to match(/\A[A-Za-z0-9]{7}\z/)
    end

    context "when the generated code is taken" do
      before do
        create(:link, code: "taken01")
        allow(SecureRandom).to receive(:alphanumeric).with(7).and_return("taken01", "fresh01")
      end

      it "retries with another code" do
        expect(result).to be_success
        expect(link.reload.code).to eq("fresh01")
      end

      it "keeps the enclosing transaction usable" do
        Link.transaction do
          result

          expect(Link.count).to eq(2)
        end
      end
    end

    context "when every generated code is taken" do
      before do
        create(:link, code: "taken01")
        allow(SecureRandom).to receive(:alphanumeric).with(7).and_return("taken01")
      end

      it "gives up after 5 attempts" do
        expect { result }.to raise_error(ShortCode::Exhausted)
        expect(SecureRandom).to have_received(:alphanumeric).exactly(5).times
      end
    end

    context "when the generated code is reserved" do
      before { allow(SecureRandom).to receive(:alphanumeric).with(7).and_return("support", "fresh01") }

      it "uses another code" do
        expect(result.value.code).to eq("fresh01")
      end
    end

    context "when another unique constraint is violated" do
      let(:link) { build(:link, id: create(:link).id) }

      it "raises without retrying" do
        expect { result }.to raise_error(ActiveRecord::RecordNotUnique)
      end
    end

    context "when the link is invalid" do
      let(:link) { build(:link, destination_url: "ftp://example.com") }

      it "fails with the unsaved link" do
        expect(result).to have_attributes(failure?: true, error: :invalid, value: link)
        expect(link).not_to be_persisted
        expect(link.errors).to include(:destination_url)
      end
    end
  end
end
