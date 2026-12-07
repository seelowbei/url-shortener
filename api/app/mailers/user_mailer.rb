class UserMailer < ApplicationMailer
  def welcome
    @user = params[:user]
    @links_url = "#{Rails.configuration.x.app_origin}/links"
    mail(to: @user.email, subject: "Welcome to Cellow URL Shortener")
  end
end
