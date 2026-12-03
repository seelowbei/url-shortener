class UserMailer < ApplicationMailer
  def welcome
    @user = params[:user]
    @dashboard_url = "#{Rails.configuration.x.app_origin}/dashboard"
    mail(to: @user.email, subject: "Welcome to Cellow URL Shortener")
  end
end
