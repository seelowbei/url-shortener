class User < ApplicationRecord
  EMAIL_MAX_LENGTH = 254
  EMAIL_INDEX = "index_users_on_email"
  PASSWORD_MIN_LENGTH = 12
  RESET_TOKEN_LIFETIME = 15.minutes

  has_secure_password reset_token: { expires_in: RESET_TOKEN_LIFETIME }

  has_many :sessions, dependent: :destroy
  has_many :links

  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :email, presence: true, length: { maximum: EMAIL_MAX_LENGTH }
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true }
  validates :email, uniqueness: true, unless: -> { errors.include?(:email) }
  validates :password, length: { minimum: PASSWORD_MIN_LENGTH }, allow_nil: true

  def self.find_by_credentials(email: nil, password: nil)
    return if password.to_s.bytesize > ActiveModel::SecurePassword::MAX_PASSWORD_LENGTH_ALLOWED

    authenticate_by(email:, password:)
  end

  def self.email_taken?(error)
    error.message.include?(EMAIL_INDEX)
  end
end
