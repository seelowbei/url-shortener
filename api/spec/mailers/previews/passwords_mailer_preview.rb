class PasswordsMailerPreview < ActionMailer::Preview
  def reset
    PasswordsMailer.with(user: User.new(email: "user@example.com", password: "correct-horse-battery")).reset
  end

  def changed
    PasswordsMailer.with(user: User.new(email: "user@example.com")).changed
  end
end
