class LinkResource
  include Alba::Resource

  attributes :code, :destination_url, :short_url, :custom_alias, :clicks_count, :analytics_enabled, :status

  attribute :created_at do |link|
    link.created_at.as_json
  end

  attribute :expires_at do |link|
    link.expires_at&.as_json
  end
end
