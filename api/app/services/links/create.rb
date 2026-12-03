module Links
  class Create < ApplicationService
    def initialize(url:, user:, custom_alias: nil)
      @url = url
      @user = user
      @custom_alias = custom_alias
    end

    def call
      custom_alias.present? ? create_with_alias : SaveWithShortCode.call(Link.new(destination_url: url, user:))
    end

    private
      attr_reader :url, :user, :custom_alias

      def create_with_alias
        link = Link.new(destination_url: url, user:, code: custom_alias, custom_alias: true)
        saved = Link.transaction(requires_new: true) { link.save }
        saved ? success(link) : failure(:invalid, link)
      rescue ActiveRecord::RecordNotUnique => error
        raise unless Link.code_taken?(error)

        link.errors.add(:code, :taken)
        failure(:alias_taken, link)
      end
  end
end
