class Link < ApplicationRecord
  CODE_FORMAT = /\A[A-Za-z0-9_-]{3,30}\z/
  CODE_INDEX = "index_links_on_code"
  URL_MAX_LENGTH = 2048
  RESCAN_AFTER = 7.days
  RESERVED_CODES = %w[
    about account admin api app assets auth dashboard docs health help jobs links login logout
    me new public register settings signin signout signup static stats status support up www
  ].freeze

  belongs_to :user, optional: true

  enum :scan_status, %w[pending clean flagged].index_by(&:itself), prefix: :scan, validate: true

  normalizes :code, with: ->(value) { value.strip }
  normalizes :destination_url, with: ->(url) { UrlNormalizer.normalize(url) }

  validates :code, presence: true, format: { with: CODE_FORMAT, allow_blank: true }
  validates :destination_url, presence: true, length: { maximum: URL_MAX_LENGTH }, unless: :malformed_destination_url?
  validate :code_is_not_reserved
  validate :destination_url_is_web_url, if: -> { malformed_destination_url? || destination_url.present? }

  scope :live, -> { where(deleted_at: nil) }
  scope :active, -> { where(disabled_at: nil, flagged_at: nil) }
  scope :anonymous, -> { where(user_id: nil) }
  scope :public_stats, -> { live.active.where(stats_public: true) }
  scope :needs_rescan, -> { live.where("last_scanned_at IS NULL OR last_scanned_at < ?", RESCAN_AFTER.ago) }
  scope :reserved_destination, -> { where("destination_url ~* ?", ReservedDomain::URL_SQL_PATTERN) }

  def self.reserved_code?(code)
    RESERVED_CODES.include?(code.to_s.downcase)
  end

  def self.code_taken?(error)
    error.message.include?(CODE_INDEX)
  end

  def self.mark_scanned(threat, at: Time.current)
    if threat
      update_all([
        "scan_status = 'flagged', flagged_at = COALESCE(flagged_at, :at), flag_reason = :threat, last_scanned_at = :at",
        { at:, threat: }
      ])
    else
      update_all(scan_status: "clean", flagged_at: nil, flag_reason: nil, last_scanned_at: at)
    end
  end

  def disabled=(value)
    self.disabled_at = value ? disabled_at || Time.current : nil
  end

  def reset_scan
    self.scan_status = "pending"
    self.flagged_at = nil
    self.flag_reason = nil
    self.last_scanned_at = nil
  end

  def mark_scanned(threat, at: Time.current)
    self.scan_status = threat ? "flagged" : "clean"
    self.flagged_at = threat ? flagged_at || at : nil
    self.flag_reason = threat
    self.last_scanned_at = at
  end

  def soft_delete!
    update!(deleted_at: Time.current)
  end

  def short_url
    "#{Rails.configuration.x.short_url_base}/#{code}"
  end

  def destination_domain
    URI.parse(destination_url).host
  end

  def status
    if disabled_at?
      "disabled"
    elsif flagged_at?
      "flagged"
    else
      "active"
    end
  end

  private
    def code_is_not_reserved
      errors.add(:code, :reserved) if self.class.reserved_code?(code)
    end

    def malformed_destination_url?
      !destination_url.nil? && !destination_url.valid_encoding?
    end

    def destination_url_is_web_url
      uri = URI.parse(destination_url)

      if !uri.is_a?(URI::HTTP) || uri.host.blank? || uri.host.include?("%")
        errors.add(:destination_url, :invalid)
      elsif uri.userinfo.present?
        errors.add(:destination_url, :userinfo)
      elsif short_host?(uri.host)
        errors.add(:destination_url, :short_host)
      end
    rescue URI::InvalidURIError
      errors.add(:destination_url, :invalid)
    end

    def short_host?(host)
      host.delete_suffix(".").casecmp?(Rails.configuration.x.short_host)
    end
end
