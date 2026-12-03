class Session < ApplicationRecord
  LIFETIME = 30.days
  TOKEN_BYTES = 32

  attr_reader :token

  belongs_to :user

  normalizes :user_agent, with: ->(value) { value.dup.force_encoding(Encoding::UTF_8).scrub("").delete("\0") }

  before_validation :generate_token, on: :create

  validates :token_digest, presence: true

  scope :active, -> { where("sessions.created_at > ?", LIFETIME.ago) }
  scope :expired, -> { where(created_at: ..LIFETIME.ago) }

  def self.find_active_by_token(token)
    return unless token.is_a?(String) && !token.empty?

    active.find_by(token_digest: digest(token))
  end

  def self.digest(token)
    OpenSSL::Digest::SHA256.hexdigest(token)
  end

  def expires_at
    created_at + LIFETIME
  end

  private
    def generate_token
      @token = SecureRandom.urlsafe_base64(TOKEN_BYTES)
      self.token_digest = self.class.digest(token)
    end
end
