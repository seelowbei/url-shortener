class LinkResource
  include Alba::Resource

  attributes :code, :destination_url

  attribute :short_url do |link|
    "#{Rails.configuration.x.short_url_base}/#{link.code}"
  end

  attributes :custom_alias, :clicks_count, :stats_public, :status

  attribute :created_at do |link|
    link.created_at.as_json
  end
end
