require "rails_helper"

RSpec.describe Analytics::FakeAdapter do
  subject(:adapter) { described_class.new }

  describe "#link_stats" do
    let(:link) { create(:link) }

    it "returns the same stats for the same link" do
      expect(adapter.link_stats(link, "30d")).to eq(adapter.link_stats(link, "30d"))
    end

    it "covers each day of the range" do
      stats = adapter.link_stats(link, "7d")

      expect(stats.timeseries.pluck(:date)).to eq((6.downto(0)).map { |days| (Time.now.utc.to_date - days).iso8601 })
    end

    it "adds up to the total" do
      stats = adapter.link_stats(link, "90d")

      expect(stats.timeseries.sum { |day| day[:clicks] }).to eq(stats.total_clicks)
      %i[referrers countries devices browsers].each do |breakdown|
        expect(stats.public_send(breakdown).sum { |entry| entry[:clicks] }).to eq(stats.total_clicks)
      end
    end
  end
end
