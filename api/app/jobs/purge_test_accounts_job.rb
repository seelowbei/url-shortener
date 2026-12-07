class PurgeTestAccountsJob < ApplicationJob
  MIN_AGE = 1.day

  queue_as :default

  def perform
    return unless Rails.configuration.x.app_env == "staging"

    User.reserved_email.where(created_at: ...MIN_AGE.ago).find_each(&:close_account!)
  end
end
