class PublicLinkResource
  include Alba::Resource

  attributes :code, :short_url, :destination_domain

  attribute :created_at do |link|
    link.created_at.as_json
  end
end
