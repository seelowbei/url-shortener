require "rails_helper"

RSpec.describe ShortCode do
  describe ".generate" do
    subject(:code) { described_class.generate }

    it { is_expected.to match(/\A[A-Za-z0-9]{7}\z/) }

    context "when the random code is reserved" do
      before { allow(SecureRandom).to receive(:alphanumeric).with(7).and_return("support", "fresh01") }

      it { is_expected.to eq("fresh01") }
    end
  end
end
