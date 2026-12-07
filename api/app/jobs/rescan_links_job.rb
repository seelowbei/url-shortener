class RescanLinksJob < ApplicationJob
  BATCH_SIZE = UrlSafety::SafeBrowsingClient::MAX_URLS

  queue_as :default

  retry_on UrlSafety::Unavailable, wait: :polynomially_longer, attempts: 5

  def perform
    return unless UrlSafety.enabled?

    client = UrlSafety::SafeBrowsingClient.new
    started_at = Time.current

    Link.needs_rescan.select(:id, :destination_url).find_in_batches(batch_size: BATCH_SIZE) do |links|
      threats = client.threats(links.map(&:destination_url).uniq)
      links.group_by { |link| threats[link.destination_url] }.each do |threat, group|
        # A destination edited since started_at has its own scan pending.
        Link.where(id: group.map(&:id), updated_at: ..started_at).mark_scanned(threat)
      end
    end
  end
end
