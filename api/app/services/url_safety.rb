module UrlSafety
  class Unavailable < StandardError; end

  def self.enabled?
    Rails.configuration.x.safe_browsing_api_key.present?
  end
end
