module Users
  class Register < ApplicationService
    def initialize(email: nil, password: nil)
      @user = User.new(email:, password:, legal_accepted_at: Time.current)
    end

    def call
      saved = User.transaction(requires_new: true) { user.save }
      return failure(:invalid, user) unless saved

      UserMailer.with(user:).welcome.deliver_later
      success(user)
    rescue ActiveRecord::RecordNotUnique => error
      raise unless User.email_taken?(error)

      user.errors.add(:email, :taken)
      failure(:invalid, user)
    end

    private
      attr_reader :user
  end
end
