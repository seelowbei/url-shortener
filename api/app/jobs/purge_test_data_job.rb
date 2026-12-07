class PurgeTestDataJob < ApplicationJob
  MIN_AGE = 1.day

  queue_as :default

  def perform
    return unless Rails.configuration.x.app_env == "staging"

    cutoff = MIN_AGE.ago
    User.reserved_email.where(created_at: ...cutoff).find_each do |user|
      User.transaction do
        Link.where(user_id: user.id).delete_all
        user.close_account!
      end
    end
    Link.anonymous.reserved_destination.where(created_at: ...cutoff).in_batches(of: 1000).delete_all
  end
end
