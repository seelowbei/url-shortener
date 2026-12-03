class User < ApplicationRecord
  EMAIL_MAX_LENGTH = 254
  EMAIL_INDEX = "index_users_on_email_address"
  PASSWORD_MIN_LENGTH = 12

  has_secure_password reset_token: false

  has_many :sessions, dependent: :destroy
  has_many :links

  normalizes :email_address, with: ->(email) { email.strip.downcase }

  validates :email_address, presence: true, length: { maximum: EMAIL_MAX_LENGTH }
  validates :email_address, format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true }
  validates :email_address, uniqueness: true, unless: -> { errors.include?(:email_address) }
  validates :password, length: { minimum: PASSWORD_MIN_LENGTH }, allow_nil: true

  def self.find_by_credentials(email_address: nil, password: nil)
    return if password.to_s.bytesize > ActiveModel::SecurePassword::MAX_PASSWORD_LENGTH_ALLOWED

    authenticate_by(email_address:, password:)
  end

  def self.email_address_taken?(error)
    error.message.include?(EMAIL_INDEX)
  end
end
