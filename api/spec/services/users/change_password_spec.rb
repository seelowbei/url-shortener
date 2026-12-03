require "rails_helper"

RSpec.describe Users::ChangePassword do
  let(:user) { create(:user) }
  def change(current_password: "correct-horse-battery", password: "brand-new-password", as: user)
    described_class.call(user: as, current_password:, password:)
  end

  it "sets the new password" do
    expect(change).to be_success
    expect(User.find_by_credentials(email: user.email, password: "brand-new-password")).to eq(user)
    expect(User.find_by_credentials(email: user.email, password: "correct-horse-battery")).to be_nil
  end

  it "deletes every session of the user and keeps other users'" do
    create_list(:session, 2, user:)
    other_user_session = create(:session)

    change

    expect(Session.all).to contain_exactly(other_user_session)
  end

  it "rejects the current password as the new one" do
    session = create(:session, user:)

    result = change(password: "correct-horse-battery")

    expect(result.error).to eq(:invalid)
    expect(result.value.errors).to be_of_kind(:password, :same_as_current)
    expect(Session).to exist(session.id)
  end

  it "enqueues one password changed email" do
    expect { change }.to have_enqueued_mail(PasswordsMailer, :changed).with(params: { user: }, args: []).once
  end

  it "stops a reset link that was already sent" do
    token = user.password_reset_token

    change

    expect(User.find_by_password_reset_token(token)).to be_nil
  end

  [ nil, "", "wrong-password-123", "a" * 73 ].each do |current_password|
    it "fails with confirmation_failed for #{current_password.to_s.truncate(12).inspect} and changes nothing" do
      other_session = create(:session, user:)

      expect { expect(change(current_password:).error).to eq(:confirmation_failed) }.not_to have_enqueued_mail
      expect(user.reload.authenticate("correct-horse-battery")).to eq(user)
      expect(Session).to exist(other_session.id)
    end
  end

  it "checks the current password before the new one" do
    expect(change(current_password: "wrong-password-123", password: "short").error).to eq(:confirmation_failed)
  end

  it "fails with confirmation_failed for an account without a password" do
    google_user = create(:user, password: nil, google_uid: "google-sub")

    expect(change(current_password: "anything-at-all", as: google_user).error).to eq(:confirmation_failed)
  end

  [ [ "short", :too_short ], [ "", :blank ], [ nil, :blank ] ].each do |password, kind|
    it "rejects #{password.inspect} as #{kind} and keeps the other sessions" do
      other_session = create(:session, user:)

      result = nil
      expect { result = change(password:) }.not_to have_enqueued_mail

      expect(result.error).to eq(:invalid)
      expect(result.value.errors).to be_of_kind(:password, kind)
      expect(Session).to exist(other_session.id)
    end
  end
end
