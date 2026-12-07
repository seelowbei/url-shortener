require "rails_helper"

RSpec.describe PurgeExpiredLinksJob do
  it "hard-deletes anonymous links at least 7 days old" do
    expired = create(:link, created_at: 7.days.ago)

    described_class.perform_now

    expect(Link.exists?(expired.id)).to be(false)
  end

  it "keeps newer anonymous links, account links and deleted account links" do
    kept = [
      create(:link, created_at: 6.days.ago),
      create(:link, user: create(:user), created_at: 30.days.ago),
      create(:link, :deleted, created_at: 30.days.ago)
    ]

    described_class.perform_now

    expect(Link.where(id: kept.map(&:id)).count).to eq(3)
  end
end
