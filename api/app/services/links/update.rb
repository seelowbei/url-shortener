module Links
  class Update < ApplicationService
    def initialize(link, attributes)
      @link = link
      @attributes = attributes
    end

    def call
      link.assign_attributes(attributes)
      new_destination = link.will_save_change_to_destination_url?

      if new_destination
        link.reset_scan
        check = UrlSafety::CheckLink.call(link)
        return check if check.failure?
      end

      unless save
        return failure(link.tracking_limit_reached? ? :tracking_limit_reached : :invalid, link)
      end

      ScanLinkJob.perform_later(link.id) if new_destination && link.scan_pending?
      success(link)
    end

    private
      attr_reader :link, :attributes

      def save
        return link.save unless link.analytics_enabled? && link.will_save_change_to_analytics_enabled?

        link.user.with_lock { link.save }
      end
  end
end
