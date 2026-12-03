class Session < ApplicationRecord
  LIFETIME = 30.days

  belongs_to :user

  normalizes :user_agent, with: ->(value) { value.dup.force_encoding(Encoding::UTF_8).scrub("").delete("\0") }

  scope :active, -> { where("sessions.created_at > ?", LIFETIME.ago) }

  def expires_at
    created_at + LIFETIME
  end
end
