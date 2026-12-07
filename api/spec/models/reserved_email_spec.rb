require "rails_helper"

RSpec.describe ReservedEmail do
  reserved = %w[e2e@example.com a@mail.example.org b@site.test c@x.invalid d@localhost e@corp.example F@EXAMPLE.NET]
  real = %w[a@example.co b@myexample.com c@testing.io d@cellow.space e@test.com]

  it "matches reserved domains" do
    expect(reserved).to all(satisfy { |address| described_class.match?(address) })
  end

  it "doesn't match real domains" do
    expect(real).to all(satisfy { |address| !described_class.match?(address) })
  end

  it "agrees with the User scope" do
    (reserved + real).each { |address| create(:user, email: address) }

    expect(User.reserved_email.pluck(:email)).to match_array(reserved.map(&:downcase))
  end
end
