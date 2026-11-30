require "rails_helper"

RSpec.describe Session do
  include ActiveSupport::Testing::TimeHelpers

  subject(:session) { create(:session) }

  it "requires a user" do
    session = build(:session, user: nil)

    expect(session).to be_invalid
    expect(session.errors).to be_of_kind(:user, :blank)
  end

  it "doesn't store an IP address" do
    expect(described_class.column_names).to contain_exactly("id", "user_id", "user_agent", "created_at", "updated_at")
  end

  describe "expiry" do
    let(:created_at) { Time.utc(2026, 1, 1) }

    before { session.update_columns(created_at: created_at) }

    it "is 30 days after creation" do
      expect(session.expires_at).to eq(Time.utc(2026, 1, 31))
    end

    it "is active until just before it expires" do
      travel_to(session.expires_at - 1.second) do
        expect(described_class.active).to contain_exactly(session)
      end
    end

    it "is not active from the moment it expires" do
      travel_to(session.expires_at) do
        expect(described_class.active).to be_empty
      end
    end

    it "is not extended by later updates" do
      travel_to(created_at + 29.days) { session.touch }

      travel_to(created_at + 30.days) do
        expect(described_class.active).to be_empty
      end
    end
  end
end
