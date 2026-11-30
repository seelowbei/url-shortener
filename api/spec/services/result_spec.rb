require "rails_helper"

RSpec.describe Result do
  describe ".success" do
    subject(:result) { described_class.success(:value) }

    it { is_expected.to have_attributes(value: :value, error: nil) }
    it { is_expected.to be_success }
    it { is_expected.not_to be_failure }
  end

  describe ".failure" do
    subject(:result) { described_class.failure(:invalid, :record) }

    it { is_expected.to have_attributes(value: :record, error: :invalid) }
    it { is_expected.to be_failure }
    it { is_expected.not_to be_success }
  end
end
