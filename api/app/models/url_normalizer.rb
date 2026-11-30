class UrlNormalizer
  ORIGIN_AND_REST = %r{\A([a-z][a-z0-9+.-]*://[^/?#]*)(.*)\z}mi

  def self.normalize(url)
    return url unless url.valid_encoding?

    origin, rest = url.strip.match(ORIGIN_AND_REST)&.captures
    return url.strip unless origin&.ascii_only?

    origin + rest.gsub(/[^[:ascii:]]/) { |character| percent_encode(character) }
  end

  def self.percent_encode(character)
    character.bytes.map { |byte| format("%%%02X", byte) }.join
  end
  private_class_method :percent_encode
end
