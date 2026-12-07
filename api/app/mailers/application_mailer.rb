class ApplicationMailer < ActionMailer::Base
  RESERVED_DOMAIN = /(\A|\.)(example(\.(com|net|org))?|test|invalid|localhost)\z/i

  self.delivery_job = MailDeliveryJob

  default from: -> { Rails.configuration.x.mail_from },
          "X-Mailjet-TrackOpen" => "0",
          "X-Mailjet-TrackClick" => "0"
  layout "mailer"

  after_action :skip_reserved_domains

  private

  def skip_reserved_domains
    domains = Array(message.to).map { |address| address.split("@").last }
    message.perform_deliveries = false if domains.any? && domains.all? { |domain| domain.match?(RESERVED_DOMAIN) }
  end
end
