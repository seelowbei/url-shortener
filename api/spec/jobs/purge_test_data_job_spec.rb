require "rails_helper"

RSpec.describe PurgeTestDataJob do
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

  it "deletes anonymous links to reserved domains older than a day" do
    link = create(:link, destination_url: "https://example.com/e2e/1/anonymous", created_at: 2.days.ago)

    perform

    expect(Link).not_to exist(link.id)
  end

  it "keeps recent, real and owned links" do
    recent = create(:link, destination_url: "https://example.com/e2e/2/anonymous", created_at: 1.hour.ago)
    real = create(:link, destination_url: "https://cellow.space/page", created_at: 2.days.ago)
    owned = create(:link, user: create(:user), destination_url: "https://example.com/page", created_at: 2.days.ago)

    perform

    expect(Link.where(id: [ recent, real, owned ])).to contain_exactly(recent, real, owned)
  end

  context "outside staging" do
    let(:app_env) { "production" }

    it "deletes nothing" do
      user = create(:user, email: "e2e-3@example.com", created_at: 2.days.ago)
      link = create(:link, destination_url: "https://example.com/e2e/3/anonymous", created_at: 2.days.ago)

      perform

      expect(User).to exist(user.id)
      expect(Link).to exist(link.id)
    end
  end
end
