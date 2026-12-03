require "rails_helper"

RSpec.describe Users::Destroy do
  let(:user) { create(:user) }

  shared_examples "deletes nothing" do
    it "keeps the user, their sessions and their links" do
      session = create(:session, user:)
      link = create(:link, user:)

      call

      expect(User).to exist(user.id)
      expect(Session).to exist(session.id)
      expect(link.reload).to have_attributes(user:, deleted_at: nil, destination_url: "https://example.com/page")
    end
  end

  context "with the right password" do
    subject(:call) { described_class.call(user:, password: "correct-horse-battery") }

    it "deletes the user and every session of theirs, and no one else's" do
      create_list(:session, 2, user:)
      other_session = create(:session)

      expect(call).to be_success
      expect(User).not_to exist(user.id)
      expect(Session.all).to contain_exactly(other_session)
    end

    it "soft-deletes and detaches every link of theirs, and no one else's" do
      links = create_list(:link, 2, user:)
      already_deleted = create(:link, :deleted, user:)
      other_link = create(:link, user: create(:user))
      anonymous_link = create(:link)

      call

      (links + [ already_deleted ]).each do |link|
        expect(link.reload).to have_attributes(user_id: nil, destination_url: "", deleted_at: be_present)
      end
      expect(other_link.reload).to have_attributes(deleted_at: nil, destination_url: "https://example.com/page")
      expect(anonymous_link.reload.deleted_at).to be_nil
    end

    it "keeps the codes taken" do
      link = create(:link, user:, code: "my-alias")

      call

      expect { create(:link, code: "my-alias") }.to raise_error(ActiveRecord::RecordNotUnique)
      expect(Link.live.find_by(code: link.code)).to be_nil
    end

    it "locks the user row" do
      allow(user).to receive(:lock!).and_call_original

      call

      expect(user).to have_received(:lock!)
    end

    it "doesn't verify a Google token" do
      allow(Google::IdTokenVerifier).to receive(:call)

      described_class.call(user:, password: "correct-horse-battery", google_credential: "id-token")

      expect(Google::IdTokenVerifier).not_to have_received(:call)
    end
  end

  [ nil, "", "wrong-password-123", "a" * 73 ].each do |password|
    context "with password #{password.to_s.truncate(20).inspect}" do
      subject(:call) { described_class.call(user:, password:) }

      it "fails with confirmation_failed" do
        expect(call.error).to eq(:confirmation_failed)
      end

      include_examples "deletes nothing"
    end
  end

  context "with a Google token instead of the password of a password account" do
    subject(:call) { described_class.call(user: create(:user, google_uid: "google-sub"), google_credential: "id-token") }

    it "fails with confirmation_failed" do
      expect(call.error).to eq(:confirmation_failed)
    end
  end

  context "with the demo user" do
    let(:user) { create(:user, email: User::DEMO_EMAIL) }

    subject(:call) { described_class.call(user:, password: "correct-horse-battery") }

    it "fails with demo_account" do
      expect(call.error).to eq(:demo_account)
    end

    include_examples "deletes nothing"
  end

  context "with a Google account without a password" do
    let(:user) { create(:user, google_uid: "google-sub", password: nil) }
    let(:verification) { Result.success(Google::IdTokenVerifier::Identity.new(uid: "google-sub", email: user.email)) }

    before { allow(Google::IdTokenVerifier).to receive(:call).and_return(verification) }

    context "and a token for the same Google account" do
      subject(:call) { described_class.call(user:, google_credential: "id-token") }

      it "deletes the user" do
        create(:session, user:)

        expect(call).to be_success
        expect(User).not_to exist(user.id)
        expect(Session).not_to exist
        expect(Google::IdTokenVerifier).to have_received(:call).with("id-token")
      end
    end

    context "and a token for another Google account" do
      subject(:call) { described_class.call(user:, google_credential: "id-token") }

      let(:verification) { Result.success(Google::IdTokenVerifier::Identity.new(uid: "other-sub", email: user.email)) }

      it "fails with confirmation_failed" do
        expect(call.error).to eq(:confirmation_failed)
      end

      include_examples "deletes nothing"
    end

    context "and a rejected token" do
      subject(:call) { described_class.call(user:, google_credential: "id-token") }

      let(:verification) { Result.failure(:invalid_credential) }

      it "fails with confirmation_failed" do
        expect(call.error).to eq(:confirmation_failed)
      end

      include_examples "deletes nothing"
    end

    context "when Google's keys can't be fetched" do
      subject(:call) { described_class.call(user:, google_credential: "id-token") }

      let(:verification) { Result.failure(:unavailable) }

      it "fails with unavailable" do
        expect(call.error).to eq(:unavailable)
      end

      include_examples "deletes nothing"
    end

    [ nil, "" ].each do |credential|
      context "and a #{credential.inspect} token" do
        subject(:call) { described_class.call(user:, google_credential: credential) }

        it "fails with confirmation_failed without verifying" do
          expect(call.error).to eq(:confirmation_failed)
          expect(Google::IdTokenVerifier).not_to have_received(:call)
        end
      end
    end

    context "and a password" do
      subject(:call) { described_class.call(user:, password: "correct-horse-battery") }

      it "fails with confirmation_failed" do
        expect(call.error).to eq(:confirmation_failed)
      end
    end
  end
end
