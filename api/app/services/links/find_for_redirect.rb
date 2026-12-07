module Links
  class FindForRedirect < ApplicationService
    def initialize(code)
      @code = code
    end

    def call
      link = find_link
      return failure(:not_found) if link.nil? || link.disabled_at? || link.expired?

      success(link)
    end

    private
      attr_reader :code

      def find_link
        Link.live.select(:id, :user_id, :analytics_enabled, :created_at, :code, :destination_url, :disabled_at, :flagged_at).find_by(code: code)
      end
  end
end
