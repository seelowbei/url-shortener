require "rails_helper"

RSpec.describe User do
  include ActiveSupport::Testing::TimeHelpers

  subject(:user) { build(:user) }

  it { is_expected.to be_valid }

  describe "#email" do
    it "strips surrounding whitespace and downcases" do
      user.email = " User@Example.COM "

      expect(user.email).to eq("user@example.com")
    end

    [ nil, "", "  " ].each do |email|
      it "requires a value instead of #{email.inspect}" do
        user.email = email

        expect(user).to be_invalid
        expect(user.errors.details[:email]).to eq([ { error: :blank } ])
      end
    end

    [ "user", "user@", "@example.com", "us er@example.com", "user@example.com\nx", "us\0er@example.com" ].each do |email|
      it "rejects #{email.inspect}" do
        user.email = email

        expect(user).to be_invalid
        expect(user.errors).to be_of_kind(:email, :invalid)
      end
    end

    it "accepts 254 characters" do
      user.email = "#{"a" * 242}@example.com"

      expect(user).to be_valid
    end

    it "rejects 255 characters" do
      user.email = "#{"a" * 243}@example.com"

      expect(user).to be_invalid
      expect(user.errors).to be_of_kind(:email, :too_long)
    end

    context "when another user has the same address" do
      before { create(:user, email: "user@example.com") }

      it "rejects it in a different case" do
        user.email = "USER@example.com"

        expect(user).to be_invalid
        expect(user.errors).to be_of_kind(:email, :taken)
      end

      it "violates the unique index in a different case" do
        attributes = { email: "other@example.com", password_digest: "digest" }
        other = described_class.insert!(attributes, returning: :id).first["id"]

        expect do
          described_class.connection.execute(
            "UPDATE users SET email = 'USER@EXAMPLE.COM' WHERE id = #{Integer(other)}"
          )
        end.to raise_error(ActiveRecord::RecordNotUnique)
      end
    end
  end

  describe "#password" do
    it "is stored only as a digest" do
      user.save!

      expect(user.password_digest).not_to include(user.password)
      expect(user.authenticate("correct-horse-battery")).to eq(user)
      expect(user.authenticate("wrong-horse-battery")).to be(false)
    end

    [ nil, "" ].each do |password|
      it "requires a value instead of #{password.inspect}" do
        user = build(:user, password: password)

        expect(user).to be_invalid
        expect(user.errors.details[:password]).to eq([ { error: :blank } ])
      end
    end

    it "rejects 11 characters" do
      user.password = "a" * 11

      expect(user).to be_invalid
      expect(user.errors).to be_of_kind(:password, :too_short)
    end

    it "counts the minimum in characters, not bytes" do
      user.password = "é" * 11

      expect(user).to be_invalid
      expect(user.errors).to be_of_kind(:password, :too_short)
    end

    [ "a" * 12, "1" * 12, "é" * 12, "a" * 72, "é" * 36, "😀" * 18 ].each do |password|
      it "accepts #{password.length} characters in #{password.bytesize} bytes (#{password.first})" do
        user.password = password

        expect(user).to be_valid
      end
    end

    [ "a" * 73, "#{"é" * 36}a", "#{"😀" * 18}a" ].each do |password|
      it "rejects #{password.length} characters in #{password.bytesize} bytes (#{password.first})" do
        user.password = password

        expect(user).to be_invalid
        expect(user.errors).to be_of_kind(:password, :password_too_long)
      end
    end

    it "isn't needed to update a saved user" do
      user.save!

      expect(described_class.find(user.id).update(email: "new@example.com")).to be(true)
    end

    it "rejects a mismatched confirmation" do
      user.password_confirmation = "other-horse-battery"

      expect(user).to be_invalid
      expect(user.errors).to be_of_kind(:password_confirmation, :confirmation)
    end

    context "with a Google account" do
      subject(:user) { build(:user, password: nil, google_uid: "google-sub") }

      it "isn't required" do
        expect(user).to be_valid
      end

      it "still rejects 11 characters" do
        user.password = "a" * 11

        expect(user).to be_invalid
        expect(user.errors).to be_of_kind(:password, :too_short)
      end
    end
  end

  describe "#google_uid" do
    it "is unique" do
      create(:user, google_uid: "google-sub")

      expect { create(:user, google_uid: "google-sub") }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  describe ".find_by_credentials" do
    let!(:user) { create(:user, email: "user@example.com") }

    it "returns the user for the right password" do
      expect(described_class.find_by_credentials(email: "user@example.com", password: "correct-horse-battery")).to eq(user)
    end

    it "returns nil for a wrong password" do
      expect(described_class.find_by_credentials(email: "user@example.com", password: "wrong-horse-battery")).to be_nil
    end

    it "returns nil for a user without a password" do
      create(:user, email: "google@example.com", password: nil, google_uid: "google-sub")

      expect(described_class.find_by_credentials(email: "google@example.com", password: "correct-horse-battery")).to be_nil
    end

    {
      "an unknown email address" => "unknown@example.com", "a user without a password" => "google@example.com"
    }.each do |description, email|
      it "still hashes the password for #{description}, so the response takes as long" do
        create(:user, email: "google@example.com", password: nil, google_uid: "google-sub")
        allow(BCrypt::Password).to receive(:create).and_call_original

        described_class.find_by_credentials(email:, password: "correct-horse-battery")

        expect(BCrypt::Password).to have_received(:create).once
      end
    end

    [ [ nil, "x" ], [ "", "x" ], [ "user@example.com", nil ], [ "user@example.com", "" ] ].each do |email, password|
      it "returns nil for email #{email.inspect} and password #{password.inspect}" do
        expect(described_class.find_by_credentials(email:, password:)).to be_nil
      end
    end
  end

  describe "#password_reset_token" do
    let(:user) { create(:user) }

    it "finds the user" do
      expect(described_class.find_by_password_reset_token(user.password_reset_token)).to eq(user)
    end

    it "expires after 15 minutes" do
      token = user.password_reset_token

      travel 15.minutes + 1.second

      expect(described_class.find_by_password_reset_token(token)).to be_nil
    end

    it "stops working once the password changes" do
      token = user.password_reset_token

      user.update!(password: "new-correct-horse-battery")

      expect(described_class.find_by_password_reset_token(token)).to be_nil
    end

    context "with a Google account without a password" do
      let(:user) { create(:user, password: nil, google_uid: "google-sub") }

      it "finds the user" do
        expect(described_class.find_by_password_reset_token(user.password_reset_token)).to eq(user)
      end

      it "stops working once a password is set" do
        token = user.password_reset_token

        user.update!(password: "new-correct-horse-battery")

        expect(described_class.find_by_password_reset_token(token)).to be_nil
      end
    end
  end

  describe "#sessions" do
    it "are destroyed with the user" do
      session = create(:session)

      session.user.destroy!

      expect(Session).not_to exist(session.id)
    end
  end

  describe "#tracked_links_limit" do
    let(:user) { create(:user, email: "owner@example.com") }

    around do |example|
      original = Rails.configuration.x.unlimited_tracking_emails
      Rails.configuration.x.unlimited_tracking_emails = [ "owner@example.com" ]
      example.run
    ensure
      Rails.configuration.x.unlimited_tracking_emails = original
    end

    it "is nil for an unlimited user" do
      expect([ user.unlimited_tracking?, user.tracked_links_limit ]).to eq([ true, nil ])
    end

    it "is 3 for everyone else" do
      other = create(:user)

      expect([ other.unlimited_tracking?, other.tracked_links_limit ]).to eq([ false, 3 ])
    end
  end

  describe "#links" do
    let!(:link) { create(:link, user: user) }

    before { create(:link) }

    it "contains only the user's links" do
      expect(user.links).to contain_exactly(link)
    end
  end
end
