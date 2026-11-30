module Links
  class FindForRedirect
    def self.call(code)
      new(code).call
    end

    def initialize(code)
      @code = code
    end

    def call
      link = find_link
      return Result.failure(:not_found) if link.nil? || link.disabled_at?

      Result.success(link)
    end

    private
      attr_reader :code

      def find_link
        Link.live.select(:id, :code, :destination_url, :disabled_at, :flagged_at).find_by(code: code)
      end
  end
end
