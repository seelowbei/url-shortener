class ApplicationMailer < ActionMailer::Base
  self.delivery_job = MailDeliveryJob

  default from: -> { Rails.configuration.x.mail_from },
          "X-Mailjet-TrackOpen" => "0",
          "X-Mailjet-TrackClick" => "0"
  layout "mailer"

  after_action :skip_reserved_domains

  private

  def skip_reserved_domains
    recipients = Array(message.to)
    message.perform_deliveries = false if recipients.any? && recipients.all? { |address| ReservedDomain.email?(address) }
  end
end
