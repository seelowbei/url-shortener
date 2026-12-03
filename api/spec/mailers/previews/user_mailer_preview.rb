class UserMailerPreview < ActionMailer::Preview
  def welcome
    UserMailer.with(user: User.new(email: "new.user@example.com")).welcome
  end
end
