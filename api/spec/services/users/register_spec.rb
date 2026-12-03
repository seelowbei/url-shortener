require "rails_helper"

RSpec.describe Users::Register do
  subject(:result) { described_class.call(email_address: "user@example.com", password: "correct-horse-battery") }

  it "creates the user" do
    expect(result).to be_success
    expect(result.value).to be_persisted.and have_attributes(email_address: "user@example.com")
  end

  it "re-raises a violation of another unique index" do
    allow_any_instance_of(User).to receive(:save).and_raise(ActiveRecord::RecordNotUnique, "other_index")

    expect { result }.to raise_error(ActiveRecord::RecordNotUnique)
  end
end
