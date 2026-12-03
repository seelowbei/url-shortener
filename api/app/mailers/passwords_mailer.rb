class PasswordsMailer < ApplicationMailer
  def reset
    @user = params[:user]
    @reset_url = "#{Rails.configuration.x.app_origin}/reset-password#token=#{@user.password_reset_token}"
    mail(to: @user.email, subject: "Reset your Cellow URL Shortener password")
  end
end
