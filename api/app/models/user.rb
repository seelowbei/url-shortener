class User < ApplicationRecord
  EMAIL_MAX_LENGTH = 254
  PASSWORD_MIN_LENGTH = 12

  has_secure_password reset_token: false

  has_many :sessions, dependent: :destroy
  has_many :links

  normalizes :email_address, with: ->(email) { email.strip.downcase }

  validates :email_address, presence: true, length: { maximum: EMAIL_MAX_LENGTH }
  validates :email_address, format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true }
  validates :email_address, uniqueness: true, unless: -> { errors.include?(:email_address) }
  validates :password, length: { minimum: PASSWORD_MIN_LENGTH }, allow_nil: true
end
