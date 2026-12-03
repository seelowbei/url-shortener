class ApplicationMailer < ActionMailer::Base
  self.delivery_job = MailDeliveryJob

  default from: -> { Rails.configuration.x.mail_from },
          "X-Mailjet-TrackOpen" => "0",
          "X-Mailjet-TrackClick" => "0"
  layout "mailer"
end
