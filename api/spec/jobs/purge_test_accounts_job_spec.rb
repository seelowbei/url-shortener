require "rails_helper"

RSpec.describe PurgeTestAccountsJob do
  subject(:perform) { described_class.perform_now }

  let(:app_env) { "staging" }

  around do |example|
    original = Rails.configuration.x.app_env
    Rails.configuration.x.app_env = app_env
    example.run
  ensure
    Rails.configuration.x.app_env = original
  end

  it "closes test accounts older than a day, with their sessions and links" do
    user = create(:user, email: "e2e-1@example.com", created_at: 2.days.ago)
    create(:session, user:)
    link = create(:link, user:)

    perform

    expect(User).not_to exist(user.id)
    expect(Session.where(user_id: user.id)).to be_empty
    expect(link.reload).to have_attributes(user_id: nil, destination_url: "", deleted_at: be_present)
  end

  it "keeps test accounts made in the last day" do
    user = create(:user, email: "e2e-2@example.com", created_at: 1.hour.ago)

    perform

    expect(User).to exist(user.id)
  end

  it "keeps real accounts" do
    user = create(:user, email: "someone@cellow.space", created_at: 2.days.ago)

    perform

    expect(User).to exist(user.id)
  end

  context "outside staging" do
    let(:app_env) { "production" }

    it "deletes nothing" do
      user = create(:user, email: "e2e-3@example.com", created_at: 2.days.ago)

      perform

      expect(User).to exist(user.id)
    end
  end
end
