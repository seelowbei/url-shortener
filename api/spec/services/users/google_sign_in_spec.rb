require "rails_helper"

RSpec.describe Users::GoogleSignIn do
  include ActiveSupport::Testing::TimeHelpers

  subject(:result) { described_class.call(credential: "id-token", legal_accepted:) }

  let(:legal_accepted) { true }

  let(:identity) { Google::IdTokenVerifier::Identity.new(uid: "google-sub", email: "user@example.com") }

  before { allow(Google::IdTokenVerifier).to receive(:call).with("id-token").and_return(Result.success(identity)) }

  context "with a new Google account" do
    it "creates a user without a password" do
      expect { result }.to change(User, :count).by(1)
      expect(result.value.user).to have_attributes(email: "user@example.com", google_uid: "google-sub", password_digest: nil)
      expect(result.value.password_removed).to be(false)
    end

    it "records when the user agreed to the terms and privacy policy" do
      freeze_time

      expect(result.value.user.legal_accepted_at).to eq(Time.current)
    end

    context "when the agreement notice was not shown" do
      let(:legal_accepted) { false }

      it "records no agreement" do
        expect(result.value.user.legal_accepted_at).to be_nil
      end
    end

    it "enqueues the welcome email" do
      expect { result }.to have_enqueued_mail(UserMailer, :welcome).with(params: { user: an_instance_of(User) }, args: [])
    end
  end

  context "with a returning Google user" do
    let!(:user) { create(:user, email: "old@example.com", google_uid: "google-sub", password: nil) }

    it "finds the user by Google account ID, not email address" do
      expect(result.value).to have_attributes(user:, password_removed: false)
      expect(user.reload.email).to eq("old@example.com")
    end

    it "records the agreement again" do
      user.update!(legal_accepted_at: 1.week.ago)
      freeze_time

      result

      expect(user.reload.legal_accepted_at).to eq(Time.current)
    end

    context "when the agreement notice was not shown" do
      let(:legal_accepted) { false }

      it "keeps the earlier agreement" do
        user.update!(legal_accepted_at: 1.week.ago.round)

        expect { result }.not_to change { user.reload.legal_accepted_at }
      end
    end

    it "keeps the sessions and sends no email" do
      session = create(:session, user:)

      expect { result }.not_to have_enqueued_mail

      expect(Session).to exist(session.id)
    end
  end

  context "with a password account that has the same Gmail address" do
    let(:identity) { Google::IdTokenVerifier::Identity.new(uid: "google-sub", email: "user@gmail.com") }
    let!(:user) { create(:user, email: "User@Gmail.com") }
    let!(:session) { create(:session, user:) }

    it "links the Google account and removes the password" do
      expect(result.value).to have_attributes(user:, password_removed: true)
      expect(user.reload).to have_attributes(google_uid: "google-sub", password_digest: nil)
    end

    it "records the agreement" do
      freeze_time

      result

      expect(user.reload.legal_accepted_at).to eq(Time.current)
    end

    context "when the agreement notice was not shown" do
      let(:legal_accepted) { false }

      it "records no agreement" do
        result

        expect(user.reload.legal_accepted_at).to be_nil
      end
    end

    it "deletes the user's sessions" do
      result

      expect(Session).not_to exist(session.id)
    end

    it "sends no welcome email" do
      expect { result }.not_to have_enqueued_mail
    end
  end

  context "with a Google Workspace account whose domain matches the email address" do
    let(:identity) do
      Google::IdTokenVerifier::Identity.new(uid: "google-sub", email: "user@example.com", hosted_domain: "Example.com")
    end
    let!(:user) { create(:user, email: "user@example.com") }

    it "links the Google account" do
      expect(result.value).to have_attributes(user:, password_removed: true)
    end
  end

  context "with an existing account whose email address Google doesn't own" do
    let!(:user) { create(:user, email: "user@example.com") }
    let!(:session) { create(:session, user:) }

    it "fails with account_exists and changes nothing" do
      expect(result.error).to eq(:account_exists)
      expect(user.reload).to have_attributes(google_uid: nil, password_digest: be_present, legal_accepted_at: nil)
      expect(Session).to exist(session.id)
    end

    it "doesn't trust a hosted domain for a different email domain" do
      allow(Google::IdTokenVerifier).to receive(:call).and_return(
        Result.success(identity.with(hosted_domain: "other.example"))
      )

      expect(result.error).to eq(:account_exists)
    end

    it "doesn't link over another Google account" do
      user.update!(google_uid: "other-sub", password: nil)

      expect(result.error).to eq(:account_exists)
      expect(user.reload.google_uid).to eq("other-sub")
    end
  end

  context "when a concurrent first login creates the user between the lookups and the insert" do
    let!(:user) { create(:user, email: "user@example.com", google_uid: "google-sub", password: nil) }

    before do
      allow(User).to receive(:find_by).and_call_original
      allow(User).to receive(:find_by).with(google_uid: "google-sub").and_return(nil, user)
      allow(User).to receive(:find_by).with(email: "user@example.com").and_return(nil)
    end

    it "looks the user up again" do
      expect(result.value).to have_attributes(user:, password_removed: false)
      expect(User.count).to eq(1)
    end

    it "sends no welcome email" do
      expect { result }.not_to have_enqueued_mail
    end

    it "also looks it up again when the insert hits the unique index" do
      allow(User).to receive(:create!).and_raise(ActiveRecord::RecordNotUnique, User::EMAIL_INDEX)

      expect(result.value.user).to eq(user)
    end

    it "gives up after one retry" do
      allow(User).to receive(:find_by).with(google_uid: "google-sub").and_return(nil)

      expect { result }.to raise_error(ActiveRecord::RecordInvalid)
    end
  end

  it "doesn't treat a lookalike domain as Gmail" do
    create(:user, email: "user@notgmail.com")
    allow(Google::IdTokenVerifier).to receive(:call).and_return(
      Result.success(Google::IdTokenVerifier::Identity.new(uid: "google-sub", email: "user@notgmail.com"))
    )

    expect(result.error).to eq(:account_exists)
  end

  it "passes on a verifier failure" do
    allow(Google::IdTokenVerifier).to receive(:call).and_return(Result.failure(:unavailable))

    expect(result.error).to eq(:unavailable)
    expect(User.count).to eq(0)
  end
end
