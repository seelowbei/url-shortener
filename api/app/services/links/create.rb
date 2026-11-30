module Links
  class Create
    def self.call(url:, custom_alias: nil)
      new(url:, custom_alias:).call
    end

    def initialize(url:, custom_alias: nil)
      @url = url
      @custom_alias = custom_alias
    end

    def call
      custom_alias.present? ? create_with_alias : SaveWithShortCode.call(Link.new(destination_url: url))
    end

    private
      attr_reader :url, :custom_alias

      def create_with_alias
        link = Link.new(destination_url: url, code: custom_alias, custom_alias: true)
        saved = Link.transaction(requires_new: true) { link.save }
        saved ? Result.success(link) : Result.failure(:invalid, link)
      rescue ActiveRecord::RecordNotUnique => error
        raise unless Link.code_taken?(error)

        link.errors.add(:code, :taken)
        Result.failure(:alias_taken, link)
      end
  end
end
