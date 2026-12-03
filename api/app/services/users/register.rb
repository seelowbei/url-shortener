module Users
  class Register < ApplicationService
    def initialize(email_address: nil, password: nil)
      @user = User.new(email_address:, password:)
    end

    def call
      saved = User.transaction(requires_new: true) { user.save }
      saved ? success(user) : failure(:invalid, user)
    rescue ActiveRecord::RecordNotUnique => error
      raise unless User.email_address_taken?(error)

      user.errors.add(:email_address, :taken)
      failure(:invalid, user)
    end

    private
      attr_reader :user
  end
end
