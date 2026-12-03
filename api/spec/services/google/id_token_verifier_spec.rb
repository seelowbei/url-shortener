require "rails_helper"

RSpec.describe Google::IdTokenVerifier do
  subject(:result) { described_class.call("id-token", client_id: "client-id") }

  let(:payload) { { "sub" => "google-sub", "email" => "user@example.com", "email_verified" => true } }

  before { allow(Google::Auth::IDTokens).to receive(:verify_oidc).and_return(payload) }

  it "returns the Google account ID and email address" do
    expect(result).to be_success
    expect(result.value).to eq(described_class::Identity.new(uid: "google-sub", email: "user@example.com"))
  end

  it "returns the Google Workspace domain" do
    payload["hd"] = "example.com"

    expect(result.value.hosted_domain).to eq("example.com")
  end

  it "checks the audience against the client ID" do
    result

    expect(Google::Auth::IDTokens).to have_received(:verify_oidc).with("id-token", aud: "client-id")
  end

  it "uses GOOGLE_CLIENT_ID by default" do
    allow(Rails.configuration.x).to receive(:google_client_id).and_return("configured-id")

    described_class.call("id-token")

    expect(Google::Auth::IDTokens).to have_received(:verify_oidc).with("id-token", aud: "configured-id")
  end

  [
    Google::Auth::IDTokens::SignatureError, Google::Auth::IDTokens::ExpiredTokenError,
    Google::Auth::IDTokens::AudienceMismatchError, Google::Auth::IDTokens::IssuerMismatchError
  ].each do |error|
    it "rejects a token that raises #{error.name.demodulize}" do
      allow(Google::Auth::IDTokens).to receive(:verify_oidc).and_raise(error)

      expect(result.error).to eq(:invalid_credential)
    end
  end

  [ false, "true", nil ].each do |email_verified|
    it "rejects email_verified #{email_verified.inspect}" do
      payload["email_verified"] = email_verified

      expect(result.error).to eq(:invalid_credential)
    end
  end

  %w[sub email].each do |claim|
    it "rejects a token without #{claim}" do
      payload.delete(claim)

      expect(result.error).to eq(:invalid_credential)
    end
  end

  [ nil, "" ].each do |credential|
    it "rejects #{credential.inspect} without calling Google" do
      expect(described_class.call(credential, client_id: "client-id").error).to eq(:invalid_credential)
      expect(Google::Auth::IDTokens).not_to have_received(:verify_oidc)
    end
  end

  it "rejects every token without a client ID" do
    expect(described_class.call("id-token", client_id: nil).error).to eq(:invalid_credential)
    expect(Google::Auth::IDTokens).not_to have_received(:verify_oidc)
  end

  [
    Google::Auth::IDTokens::KeySourceError, SocketError, Errno::ECONNREFUSED, Net::OpenTimeout, Net::ReadTimeout,
    OpenSSL::SSL::SSLError
  ].each do |error|
    it "reports Google as unavailable when fetching its keys raises #{error.name}" do
      allow(Google::Auth::IDTokens).to receive(:verify_oidc).and_raise(error)

      expect(result.error).to eq(:unavailable)
    end
  end
end
