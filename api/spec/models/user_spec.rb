require "rails_helper"

RSpec.describe User do
  subject(:user) { build(:user) }

  it { is_expected.to be_valid }

  describe "#email_address" do
    it "strips surrounding whitespace and downcases" do
      user.email_address = " User@Example.COM "

      expect(user.email_address).to eq("user@example.com")
    end

    [ nil, "", "  " ].each do |email_address|
      it "requires a value instead of #{email_address.inspect}" do
        user.email_address = email_address

        expect(user).to be_invalid
        expect(user.errors.details[:email_address]).to eq([ { error: :blank } ])
      end
    end

    [ "user", "user@", "@example.com", "us er@example.com", "user@example.com\nx", "us\0er@example.com" ].each do |email_address|
      it "rejects #{email_address.inspect}" do
        user.email_address = email_address

        expect(user).to be_invalid
        expect(user.errors).to be_of_kind(:email_address, :invalid)
      end
    end

    it "accepts 254 characters" do
      user.email_address = "#{"a" * 242}@example.com"

      expect(user).to be_valid
    end

    it "rejects 255 characters" do
      user.email_address = "#{"a" * 243}@example.com"

      expect(user).to be_invalid
      expect(user.errors).to be_of_kind(:email_address, :too_long)
    end

    context "when another user has the same address" do
      before { create(:user, email_address: "user@example.com") }

      it "rejects it in a different case" do
        user.email_address = "USER@example.com"

        expect(user).to be_invalid
        expect(user.errors).to be_of_kind(:email_address, :taken)
      end

      it "violates the unique index in a different case" do
        attributes = { email_address: "other@example.com", password_digest: "digest" }
        other = described_class.insert!(attributes, returning: :id).first["id"]

        expect do
          described_class.connection.execute(
            "UPDATE users SET email_address = 'USER@EXAMPLE.COM' WHERE id = #{Integer(other)}"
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

      expect(described_class.find(user.id).update(email_address: "new@example.com")).to be(true)
    end

    it "has no reset token" do
      expect(user).not_to respond_to(:password_reset_token)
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
