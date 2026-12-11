require "rails_helper"

RSpec.describe ClickJob do
  include ActiveJob::TestHelper

  let(:link) { create(:link) }
  let(:occurred_at) { Time.utc(2026, 12, 4, 23, 59, 30) }
  let(:user_agent) { "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36" }
  let(:referrer) { "https://news.example.org/thread?id=1" }
  let(:arguments) do
    { link_id: link.id, link_code: link.code, occurred_at:, ip: "203.0.113.7", user_agent:, referrer: }
  end
  let(:adapter) { instance_spy(Analytics::FakeAdapter) }

  before { allow(Analytics).to receive(:adapter).and_return(adapter) }

  it "runs on the analytics queue" do
    expect { described_class.perform_later(**arguments) }.to have_enqueued_job.on_queue("analytics")
  end

  it "does not log its arguments" do
    expect(described_class.log_arguments?).to be(false)
  end

  it "increments the link's click count" do
    expect { described_class.perform_now(**arguments) }.to change { link.reload.clicks_count }.by(1)
  end

  it "captures a link_clicked event at the click time" do
    described_class.perform_now(**arguments)

    expect(adapter).to have_received(:capture).with(
      event: "link_clicked",
      distinct_id: Visitor.new(ip: "203.0.113.7", user_agent:).id(on: Date.new(2026, 12, 4)),
      timestamp: occurred_at,
      properties: {
        link_id: link.id,
        link_code: link.code,
        environment: "test",
        "$ip": "203.0.113.7",
        "$referrer": referrer,
        "$referring_domain": "news.example.org",
        "$process_person_profile": false,
        "$browser": "Chrome",
        "$os": "macOS",
        "$device_type": "Desktop"
      }
    )
  end

  [ nil, "", "not a url", "http://[bad" ].each do |value|
    it "marks a #{value.inspect} referrer as direct" do
      described_class.perform_now(**arguments, referrer: value)

      expect(adapter).to have_received(:capture).with(hash_including(properties: hash_including("$referring_domain": "$direct")))
    end
  end

  context "when capturing fails" do
    before { allow(adapter).to receive(:capture).and_raise(Analytics::CaptureFailed) }

    it "counts the click once across retries" do
      expect { perform_enqueued_jobs { described_class.perform_later(**arguments) } }.to change { link.reload.clicks_count }.by(1)
    end

    it "tries 5 times, then drops the event" do
      perform_enqueued_jobs { described_class.perform_later(**arguments) }

      expect(adapter).to have_received(:capture).exactly(5).times
    end
  end

  context "when anything else fails" do
    let(:error) { RuntimeError.new("boom") }

    before do
      allow(adapter).to receive(:capture).and_raise(error)
      allow(Sentry).to receive(:capture_exception)
    end

    it "discards the job instead of keeping it as failed" do
      expect { described_class.perform_now(**arguments) }.not_to raise_error
    end

    it "reports the error to Sentry" do
      described_class.perform_now(**arguments)

      expect(Sentry).to have_received(:capture_exception).with(error)
    end
  end
end
