module Links
  class Create
    def self.call(...) = new(...).call

    def initialize(url:, custom_alias: nil)
      @url = url
      @custom_alias = custom_alias
    end

    def call
      custom_alias.present? ? create_with_alias : ShortCode.call(Link.new(destination_url: url))
    end

    private
      attr_reader :url, :custom_alias

      def create_with_alias
        link = Link.new(destination_url: url, code: custom_alias, custom_alias: true)

        # The savepoint keeps a caller's transaction usable after a collision.
        saved = Link.transaction(requires_new: true) { link.save }
        saved ? Result.success(link) : Result.failure(:invalid, link)
      rescue ActiveRecord::RecordNotUnique => error
        raise unless error.message.include?(ShortCode::CODE_INDEX)

        link.errors.add(:code, :taken)
        Result.failure(:alias_taken, link)
      end
  end
end
