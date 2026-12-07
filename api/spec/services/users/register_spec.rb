require "rails_helper"

RSpec.describe Users::Register do
  include ActiveSupport::Testing::TimeHelpers

  subject(:result) { described_class.call(email: "user@example.com", password: "correct-horse-battery") }

  it "creates the user" do
    expect(result).to be_success
    expect(result.value).to be_persisted.and have_attributes(email: "user@example.com")
  end

  it "records when the user agreed to the terms and privacy policy" do
    freeze_time

    expect(result.value.legal_accepted_at).to eq(Time.current)
  end

  it "enqueues the welcome email" do
    expect { result }.to have_enqueued_mail(UserMailer, :welcome).with(params: { user: an_instance_of(User) }, args: [])
  end

  it "enqueues no email when the user is invalid" do
    expect { described_class.call(email: "user", password: "short") }.not_to have_enqueued_mail
  end

  it "enqueues no email when a concurrent sign-up takes the address" do
    allow_any_instance_of(User).to receive(:save).and_raise(ActiveRecord::RecordNotUnique, User::EMAIL_INDEX)

    expect { result }.not_to have_enqueued_mail
  end

  it "re-raises a violation of another unique index" do
    allow_any_instance_of(User).to receive(:save).and_raise(ActiveRecord::RecordNotUnique, "other_index")

    expect { result }.to raise_error(ActiveRecord::RecordNotUnique)
  end
end
