class Session < ApplicationRecord
  LIFETIME = 30.days

  belongs_to :user

  scope :active, -> { where("sessions.created_at > ?", LIFETIME.ago) }

  def expires_at
    created_at + LIFETIME
  end
end
