module ReservedDomain
  NAMES = "(example[.](com|net|org)|example|test|invalid|localhost)"
  EMAIL_SQL_PATTERN = "[.@]#{NAMES}$"
  URL_SQL_PATTERN = "^https?://([^/?#:]*[.])?#{NAMES}[.]?(:[0-9]*)?([/?#]|$)"
  EMAIL_REGEXP = /[.@]#{NAMES}\z/i

  def self.email?(address)
    EMAIL_REGEXP.match?(address.to_s)
  end
end
