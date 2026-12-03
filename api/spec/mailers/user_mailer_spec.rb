require "rails_helper"

RSpec.describe UserMailer do
  describe "#welcome" do
    subject(:message) { described_class.with(user:).welcome }

    let(:user) { build(:user, email: "new.user@example.com") }

    it "goes to the new user" do
      expect(message.to).to eq([ "new.user@example.com" ])
      expect(message.subject).to eq("Welcome to Cellow URL Shortener")
    end

    it "links to the dashboard in both parts" do
      dashboard_url = "#{Rails.configuration.x.app_origin}/dashboard"

      expect(message.html_part.body.to_s).to include(%(href="#{dashboard_url}"))
      expect(message.text_part.body.to_s).to include(dashboard_url)
    end

    it "asks not to reply in both parts" do
      [ message.html_part, message.text_part ].each do |part|
        expect(part.body.to_s).to include("please don't reply to it")
      end
    end
  end
end
