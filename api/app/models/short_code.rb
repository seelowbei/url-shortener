class ShortCode
  LENGTH = 7

  def self.generate
    loop do
      code = SecureRandom.alphanumeric(LENGTH)
      return code unless Link.reserved_code?(code)
    end
  end
end
