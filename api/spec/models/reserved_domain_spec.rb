require "rails_helper"

RSpec.describe ReservedDomain do
  describe "emails" do
    reserved = %w[e2e@example.com a@mail.example.org b@site.test c@x.invalid d@localhost e@corp.example F@EXAMPLE.NET]
    real = %w[a@example.co b@myexample.com c@testing.io d@cellow.space e@test.com]

    it "matches reserved domains" do
      expect(reserved).to all(satisfy { |address| described_class.email?(address) })
    end

    it "doesn't match real domains" do
      expect(real).to all(satisfy { |address| !described_class.email?(address) })
    end

    it "agrees with the User scope" do
      (reserved + real).each { |address| create(:user, email: address) }

      expect(User.reserved_email.pluck(:email)).to match_array(reserved.map(&:downcase))
    end
  end

  describe "destination URLs" do
    reserved = %w[
      https://example.com/e2e/1 http://example.com https://www.example.org/?q=1 https://EXAMPLE.NET#top
      https://example.com.:8443/path https://site.test https://app.localhost:3000/ https://a.b.invalid/x
    ]
    real = %w[
      https://example.co/ https://myexample.com/ https://cellow.space/example.com https://test.com/
      https://example.com.evil.io/ https://evil.io/?next=https://example.com
    ]

    it "agrees with the Link scope" do
      (reserved + real).each { |url| create(:link, destination_url: url) }

      expect(Link.reserved_destination.pluck(:destination_url)).to match_array(reserved)
    end
  end
end
