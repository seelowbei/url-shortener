require "rails_helper"

RSpec.describe Users::ResetPassword do
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { create(:user) }
  let(:token) { user.password_reset_token }

  it "sets the new password" do
    result = described_class.call(token:, password: "brand-new-password")

    expect(result).to be_success
    expect(User.find_by_credentials(email: user.email, password: "brand-new-password")).to eq(user)
    expect(User.find_by_credentials(email: user.email, password: "correct-horse-battery")).to be_nil
  end

  it "sets a first password for a Google account without one" do
    google_user = create(:user, password: nil, google_uid: "google-sub")

    result = described_class.call(token: google_user.password_reset_token, password: "brand-new-password")

    expect(result).to be_success
    expect(google_user.reload.authenticate("brand-new-password")).to eq(google_user)
  end

  it "rejects an empty password for a Google account without one" do
    google_user = create(:user, password: nil, google_uid: "google-sub")

    result = described_class.call(token: google_user.password_reset_token, password: "")

    expect(result.value.errors).to be_of_kind(:password, :blank)
  end

  it "deletes every session of the user and no one else's" do
    create_list(:session, 2, user:)
    other_session = create(:session)

    described_class.call(token:, password: "brand-new-password")

    expect(Session.all).to contain_exactly(other_session)
  end

  it "enqueues one password changed email" do
    expect { described_class.call(token:, password: "brand-new-password") }
      .to have_enqueued_mail(PasswordsMailer, :changed).with(params: { user: }, args: []).once
  end

  it "sends no email when it fails" do
    expect { described_class.call(token:, password: "short") }.not_to have_enqueued_mail
  end

  it "rejects the token once it has been used" do
    used_token = token
    described_class.call(token: used_token, password: "brand-new-password")

    expect(described_class.call(token: used_token, password: "another-new-password").error).to eq(:invalid_token)
  end

  [ nil, "", "tampered" ].each do |bad_token|
    it "fails with invalid_token for #{bad_token.inspect}" do
      expect(described_class.call(token: bad_token, password: "brand-new-password").error).to eq(:invalid_token)
    end
  end

  it "fails with invalid_token for a tampered signature" do
    expect(described_class.call(token: token.chop, password: "brand-new-password").error).to eq(:invalid_token)
  end

  it "fails with invalid_token for an expired token" do
    expired = token
    travel User::RESET_TOKEN_LIFETIME + 1.second

    expect(described_class.call(token: expired, password: "brand-new-password").error).to eq(:invalid_token)
  end

  it "checks the token before the password" do
    expect(described_class.call(token: "tampered", password: "short").error).to eq(:invalid_token)
  end

  [ nil, "" ].each do |blank|
    it "rejects a #{blank.inspect} password and keeps the old one and the sessions" do
      session = create(:session, user:)

      result = described_class.call(token:, password: blank)

      expect(result.error).to eq(:invalid)
      expect(result.value.errors).to be_of_kind(:password, :blank)
      expect(user.reload.authenticate("correct-horse-battery")).to eq(user)
      expect(Session).to exist(session.id)
    end
  end

  it "rejects a short password and keeps the sessions" do
    session = create(:session, user:)

    result = described_class.call(token:, password: "short")

    expect(result.error).to eq(:invalid)
    expect(result.value.errors).to be_of_kind(:password, :too_short)
    expect(Session).to exist(session.id)
  end
end
