module Links
  class SaveWithShortCode
    MAX_ATTEMPTS = 5

    class Exhausted < StandardError; end

    def self.call(link)
      new(link).call
    end

    def initialize(link)
      @link = link
    end

    def call
      save_with_retry ? Result.success(link) : Result.failure(:invalid, link)
    end

    private
      attr_reader :link

      def save_with_retry
        attempts ||= 0
        attempts += 1
        save_with_new_code
      rescue ActiveRecord::RecordNotUnique => error
        raise unless Link.code_taken?(error)
        raise Exhausted, "no free short code after #{MAX_ATTEMPTS} attempts" if attempts >= MAX_ATTEMPTS

        retry
      end

      def save_with_new_code
        link.code = ShortCode.generate
        Link.transaction(requires_new: true) { link.save }
      end
  end
end
