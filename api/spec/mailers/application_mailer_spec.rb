require "rails_helper"

RSpec.describe ApplicationMailer do
  include ActiveJob::TestHelper

  before do
    stub_const("ProbeMailer", Class.new(ApplicationMailer) do
      def probe(to = "someone@cellow.space")
        mail(to:, subject: "Probe", body: "Hello")
      end
    end)
  end

  it "sends from MAIL_FROM with Mailjet tracking off" do
    message = ProbeMailer.probe

    expect(message.from).to eq([ Rails.configuration.x.mail_from ])
    expect(message["X-Mailjet-TrackOpen"].value).to eq("0")
    expect(message["X-Mailjet-TrackClick"].value).to eq("0")
  end

  it "delivers to a real domain" do
    expect { ProbeMailer.probe.deliver_now }.to change(ActionMailer::Base.deliveries, :count).by(1)
  end

  it "doesn't deliver to reserved domains" do
    %w[e2e@example.com a@mail.example.org b@site.test c@x.invalid d@localhost e@corp.example].each do |to|
      expect { ProbeMailer.probe(to).deliver_now }.not_to change(ActionMailer::Base.deliveries, :count)
    end
  end

  it "delivers lookalike domains" do
    %w[a@example.co b@myexample.com c@testing.io].each do |to|
      expect { ProbeMailer.probe(to).deliver_now }.to change(ActionMailer::Base.deliveries, :count).by(1)
    end
  end

  it "delivers later on the mailers queue" do
    expect { ProbeMailer.probe.deliver_later }
      .to have_enqueued_job(MailDeliveryJob).on_queue("mailers")
  end

  it "retries when the SMTP server times out" do
    allow_any_instance_of(Mail::Message).to receive(:deliver).and_raise(Net::ReadTimeout)

    ProbeMailer.probe.deliver_later
    expect { perform_enqueued_jobs }.to have_enqueued_job(MailDeliveryJob)
  end

  it "doesn't retry a rejected recipient" do
    allow_any_instance_of(Mail::Message).to receive(:deliver).and_raise(Net::SMTPFatalError.new("550"))

    ProbeMailer.probe.deliver_later
    expect { perform_enqueued_jobs }.to raise_error(Net::SMTPFatalError)
  end
end
