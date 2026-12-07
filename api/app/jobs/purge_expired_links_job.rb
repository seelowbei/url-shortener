class PurgeExpiredLinksJob < ApplicationJob
  queue_as :default

  def perform
    Link.expired.in_batches(of: 1000).delete_all
  end
end
