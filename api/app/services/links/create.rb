module Links
  class Create < ApplicationService
    def initialize(url:, user:, custom_alias: nil)
      @url = url
      @user = user
      @custom_alias = custom_alias
    end

    def call
      link = build_link
      check = UrlSafety::CheckLink.call(link)
      return check if check.failure?

      result = custom_alias.present? ? save_with_alias(link) : SaveWithShortCode.call(link)
      ScanLinkJob.perform_later(link.id) if result.success? && link.scan_pending?
      result
    end

    private
      attr_reader :url, :user, :custom_alias

      def build_link
        link = Link.new(destination_url: url, user:)
        link.assign_attributes(code: custom_alias, custom_alias: true) if custom_alias.present?
        link
      end

      def save_with_alias(link)
        saved = Link.transaction(requires_new: true) { link.save }
        saved ? success(link) : failure(:invalid, link)
      rescue ActiveRecord::RecordNotUnique => error
        raise unless Link.code_taken?(error)

        link.errors.add(:code, :taken)
        failure(:alias_taken, link)
      end
  end
end
