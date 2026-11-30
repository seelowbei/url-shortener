class ShortCode
  LENGTH = 7
  MAX_ATTEMPTS = 5
  CODE_INDEX = "index_links_on_code"

  class Exhausted < StandardError; end

  def self.call(...) = new(...).call

  def initialize(link)
    @link = link
  end

  def call
    MAX_ATTEMPTS.times do
      return save_with(generate_code)
    rescue ActiveRecord::RecordNotUnique => error
      raise unless error.message.include?(CODE_INDEX)
    end

    raise Exhausted, "no free short code after #{MAX_ATTEMPTS} attempts"
  end

  private
    attr_reader :link

    def generate_code
      loop do
        code = SecureRandom.alphanumeric(LENGTH)
        return code unless Link.reserved_code?(code)
      end
    end

    def save_with(code)
      link.code = code

      # The savepoint keeps a caller's transaction usable after a collision.
      saved = Link.transaction(requires_new: true) { link.save }
      saved ? Result.success(link) : Result.failure(:invalid, link)
    end
end
