require "rails_helper"

RSpec.describe "Parameter filtering" do
  subject(:filtered) { ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters).filter(params) }

  let(:params) do
    {
      "google" => { "credential" => "id-token" },
      "account" => { "password" => "secret-password", "google_credential" => "id-token" },
      "session" => { "email" => "user@example.com", "password" => "secret-password" },
      "password_reset" => { "token" => "reset-token" },
      "password_change" => { "current_password" => "old", "password" => "new" }
    }
  end

  it "filters every credential the auth endpoints accept" do
    expect(filtered.to_s).not_to match(/id-token|secret-password|user@example.com|reset-token|"old"|"new"/)
  end
end
