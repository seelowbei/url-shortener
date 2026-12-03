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
    expect(described_class.column_names).to contain_exactly("id", "user_id", "user_agent", "token_digest", "created_at", "updated_at")
  end

  describe "token" do
    it "is random and kept only as a SHA-256 digest" do
      other = create(:session)

      expect(session.token).to match(/\A[A-Za-z0-9_-]{43}\z/)
      expect(session.token).not_to eq(other.token)
      expect(described_class.find(session.id).attributes.values).not_to include(session.token)
      expect(session.token_digest).to eq(Digest::SHA256.hexdigest(session.token))
    end

    it "finds the active session" do
      expect(described_class.find_active_by_token(session.token)).to eq(session)
    end

    [ nil, "", 123, [ "x" ], "\xFF".b ].each do |token|
      it "finds nothing for #{token.inspect}" do
        session

        expect(described_class.find_active_by_token(token)).to be_nil
      end
    end

    it "must be unique" do
      other = create(:session)

      expect { other.update_columns(token_digest: session.token_digest) }.to raise_error(ActiveRecord::RecordNotUnique)
    end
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

    it "counts as expired from the moment it expires" do
      travel_to(session.expires_at - 1.second) { expect(described_class.expired).to be_empty }
      travel_to(session.expires_at) { expect(described_class.expired).to contain_exactly(session) }
    end

    it "is not extended by later updates" do
      travel_to(created_at + 29.days) { session.touch }

      travel_to(created_at + 30.days) do
        expect(described_class.active).to be_empty
      end
    end
  end
end
