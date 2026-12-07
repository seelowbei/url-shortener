class UserResource
  include Alba::Resource

  attributes :email

  attribute :has_password do |user|
    user.password_digest.present?
  end

  attributes :tracked_links_limit
end
