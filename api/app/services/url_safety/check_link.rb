module UrlSafety
  class CheckLink < ApplicationService
    def initialize(link, client: SafeBrowsingClient.new)
      @link = link
      @client = client
    end

    def call
      return success(link) unless UrlSafety.enabled? && valid_destination?

      threat = client.threats([ link.destination_url ]).values.first
      link.mark_scanned(threat)
      return success(link) unless threat

      link.errors.add(:destination_url, :unsafe)
      failure(:unsafe_url, link)
    rescue Unavailable
      success(link)
    end

    private
      attr_reader :link, :client

      def valid_destination?
        link.validate
        valid = link.errors.exclude?(:destination_url)
        link.errors.clear
        valid
      end
  end
end
