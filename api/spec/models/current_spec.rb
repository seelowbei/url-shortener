require "rails_helper"

RSpec.describe Current do
  after { described_class.reset }

  it "has no user without a session" do
    expect(described_class.user).to be_nil
  end

  it "takes the user from the session" do
    session = build(:session)
    described_class.session = session

    expect(described_class.user).to eq(session.user)
  end
end
