module ReservedEmail
  DOMAIN = "[.@](example[.](com|net|org)|example|test|invalid|localhost)"
  SQL_PATTERN = "#{DOMAIN}$"
  REGEXP = /#{DOMAIN}\z/i

  def self.match?(address)
    REGEXP.match?(address.to_s)
  end
end
