require "rails_helper"

RSpec.describe PasswordsMailer do
  include ActiveSupport::Testing::TimeHelpers

  describe "#reset" do
    subject(:message) { described_class.with(user:).reset }

    let(:user) { create(:user, email: "user@example.com") }
    let(:link_pattern) { %r{#{Regexp.escape(Rails.configuration.x.app_origin)}/reset-password#token=([^"\s]+)} }

    it "goes to the user" do
      expect(message.to).to eq([ "user@example.com" ])
      expect(message.subject).to eq("Reset your Cellow URL Shortener password")
    end

    it "links to the reset page with the token in the fragment in both parts" do
      expect(message.html_part.body.to_s).to match(/href="#{link_pattern}"/)
      expect(message.text_part.body.to_s).to match(link_pattern)
    end

    it "carries a token that finds the user" do
      token = message.text_part.body.to_s[link_pattern, 1]

      expect(User.find_by_password_reset_token(token)).to eq(user)
    end

    it "carries a token that expires after 15 minutes" do
      token = message.text_part.body.to_s[link_pattern, 1]

      travel 15.minutes + 1.second

      expect(User.find_by_password_reset_token(token)).to be_nil
    end

    it "keeps Mailjet tracking off" do
      expect(message["X-Mailjet-TrackClick"].value).to eq("0")
    end

    it "asks not to reply in both parts" do
      [ message.html_part, message.text_part ].each do |part|
        expect(part.body.to_s).to include("please don't reply to it")
      end
    end
  end

  describe "#changed" do
    subject(:message) { described_class.with(user:).changed }

    let(:user) { build(:user, email: "user@example.com") }

    it "goes to the user" do
      expect(message.to).to eq([ "user@example.com" ])
      expect(message.subject).to eq("Your Cellow URL Shortener password was changed")
    end

    it "points to password reset in both parts" do
      forgot_password_url = "#{Rails.configuration.x.app_origin}/forgot-password"

      expect(message.html_part.body.to_s).to include(%(href="#{forgot_password_url}"))
      expect(message.text_part.body.to_s).to include(forgot_password_url)
    end

    it "keeps Mailjet tracking off and asks not to reply" do
      expect(message["X-Mailjet-TrackClick"].value).to eq("0")
      [ message.html_part, message.text_part ].each do |part|
        expect(part.body.to_s).to include("please don't reply to it")
      end
    end
  end
end
