class ClickJob < ApplicationJob
  queue_as :analytics
  self.log_arguments = false

  # A failed execution would keep the visitor's raw IP in Solid Queue indefinitely.
  discard_on StandardError do |job, error|
    Rails.logger.error("ClickJob dropped the click for link #{job.arguments.first[:link_id]}: #{error.class}")
    Sentry.capture_exception(error)
  end

  retry_on Analytics::CaptureFailed, wait: :polynomially_longer, attempts: 5 do |job, _error|
    Rails.logger.warn("ClickJob dropped the analytics event for link #{job.arguments.first[:link_id]}")
  end

  def perform(link_id:, link_code:, occurred_at:, ip:, user_agent:, referrer:)
    # Retries must not count the click twice.
    Link.update_counters(link_id, clicks_count: 1) if executions == 1

    visitor = Visitor.new(ip:, user_agent:)
    Analytics.adapter.capture(
      event: "link_clicked",
      distinct_id: visitor.id(on: occurred_at.utc.to_date),
      timestamp: occurred_at,
      properties: {
        link_id:,
        link_code:,
        environment: Rails.configuration.x.app_env,
        "$ip": ip,
        "$referrer": referrer.presence || "$direct",
        "$referring_domain": referring_domain(referrer),
        "$process_person_profile": false,
        **visitor.properties
      }
    )
  end

  private
    def referring_domain(referrer)
      URI(referrer.to_s).host.presence || "$direct"
    rescue URI::InvalidURIError
      "$direct"
    end
end
