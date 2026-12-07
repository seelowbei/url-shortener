class User < ApplicationRecord
  EMAIL_MAX_LENGTH = 254
  EMAIL_INDEX = "index_users_on_email"
  PASSWORD_MIN_LENGTH = 12
  RESET_TOKEN_LIFETIME = 15.minutes

  has_secure_password validations: false, reset_token: { expires_in: RESET_TOKEN_LIFETIME }

  has_many :sessions, dependent: :destroy
  has_many :links

  scope :reserved_email, -> { where("email ~* ?", ReservedDomain::EMAIL_SQL_PATTERN) }

  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :email, presence: true, length: { maximum: EMAIL_MAX_LENGTH }
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true }
  validates :email, uniqueness: true, unless: -> { errors.include?(:email) }
  validates :password, length: { minimum: PASSWORD_MIN_LENGTH }, allow_nil: true
  validates :password, confirmation: { allow_nil: true }
  validate :password_digest_present, unless: :google_uid?
  validate :password_within_bcrypt_limit

  def self.find_by_credentials(email: nil, password: nil)
    return if email.to_s.empty? || password.to_s.empty?
    return if password.bytesize > ActiveModel::SecurePassword::MAX_PASSWORD_LENGTH_ALLOWED

    user = find_by(email:)
    if user&.password_digest.present?
      user if user.authenticate(password)
    else
      new(password:)
      nil
    end
  end

  def unlimited_tracking?
    Rails.configuration.x.unlimited_tracking_emails.include?(email)
  end

  def tracked_links_limit
    Link::TRACKED_LIMIT unless unlimited_tracking?
  end

  def self.email_taken?(error)
    error.message.include?(EMAIL_INDEX)
  end

  def accept_legal_terms
    update_column(:legal_accepted_at, Time.current)
  end

  def close_account!
    transaction do
      lock!
      now = Time.current
      links.update_all(deleted_at: now, user_id: nil, destination_url: "", updated_at: now)
      sessions.delete_all
      destroy!
    end
  end

  private

  def password_digest_present
    errors.add(:password, :blank) if password_digest.blank?
  end

  def password_within_bcrypt_limit
    if password.present? && password.bytesize > ActiveModel::SecurePassword::MAX_PASSWORD_LENGTH_ALLOWED
      errors.add(:password, :password_too_long)
    end
  end
end
