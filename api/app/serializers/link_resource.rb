class LinkResource
  include Alba::Resource

  attributes :code, :destination_url, :short_url, :custom_alias, :clicks_count, :stats_public, :status

  attribute :created_at do |link|
    link.created_at.as_json
  end
end
