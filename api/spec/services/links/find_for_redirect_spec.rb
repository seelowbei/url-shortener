require "rails_helper"

RSpec.describe Links::FindForRedirect do
  describe ".call" do
    subject(:result) { described_class.call(code) }

    let(:code) { "MyLink" }

    shared_examples "a failed lookup" do
      it "fails with :not_found and no link" do
        expect(result).to have_attributes(failure?: true, error: :not_found, value: nil)
      end
    end

    context "when the link is live" do
      let!(:link) { create(:link, code: "MyLink") }

      it { is_expected.to be_success }

      it "returns the link" do
        expect(result.value).to eq(link)
      end

      it "loads only the columns a redirect needs" do
        expect(result.value.attributes.keys)
          .to contain_exactly("id", "user_id", "analytics_enabled", "created_at", "code", "destination_url", "disabled_at", "flagged_at")
      end
    end

    context "when the code doesn't exist" do
      it_behaves_like "a failed lookup"
    end

    context "when the code has a different case" do
      before { create(:link, code: "mylink") }

      it_behaves_like "a failed lookup"
    end

    context "when the link is deleted" do
      before { create(:link, :deleted, code: "MyLink") }

      it_behaves_like "a failed lookup"
    end

    context "when the link is disabled" do
      before { create(:link, :disabled, code: "MyLink") }

      it_behaves_like "a failed lookup"
    end
  end
end
