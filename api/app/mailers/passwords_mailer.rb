class PasswordsMailer < ApplicationMailer
  def reset
    @user = params[:user]
    @reset_url = "#{Rails.configuration.x.app_origin}/reset-password#token=#{@user.password_reset_token}"
    mail(to: @user.email, subject: "Reset your Cellow URL Shortener password")
  end

  def changed
    @user = params[:user]
    @forgot_password_url = "#{Rails.configuration.x.app_origin}/forgot-password"
    mail(to: @user.email, subject: "Your Cellow URL Shortener password was changed")
  end
end
