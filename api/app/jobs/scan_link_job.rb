class ScanLinkJob < ApplicationJob
  queue_as :default

  retry_on UrlSafety::Unavailable, wait: :polynomially_longer, attempts: 8 do |job, _error|
    Rails.logger.warn("ScanLinkJob gave up on link #{job.arguments.first}; the nightly rescan will retry it")
  end

  def perform(link_id)
    return unless UrlSafety.enabled?

    started_at = Time.current
    link = Link.live.scan_pending.find_by(id: link_id)
    return if link.nil?

    threat = UrlSafety::SafeBrowsingClient.new.threats([ link.destination_url ]).values.first
    # A destination edited since started_at has its own scan pending.
    Link.where(id: link.id, updated_at: ..started_at).mark_scanned(threat)
  end
end
