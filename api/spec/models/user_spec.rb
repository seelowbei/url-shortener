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

      user.update!(password: "another-long-password")

      expect(described_class.find_by_password_reset_token(token)).to be_nil
    end
  end

  describe "#sessions" do
    it "are destroyed with the user" do
      session = create(:session)

      session.user.destroy!

      expect(Session).not_to exist(session.id)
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
