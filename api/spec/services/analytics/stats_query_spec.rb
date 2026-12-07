require "rails_helper"

RSpec.describe Analytics::StatsQuery do
  subject(:query) { described_class.new(link_id: 42, range: "7d", environment: "production", today:) }

  let(:today) { Date.new(2026, 12, 7) }
  let(:empty_rows) { { totals: [], timeseries: [], referrers: [], countries: [], devices: [] } }

  describe "#requests" do
    it "builds one named HogQL query per breakdown" do
      expect(query.requests.keys).to eq(%i[totals timeseries referrers countries devices])
      expect(query.requests.values.pluck(:name)).to eq(%w[link_stats_totals link_stats_timeseries link_stats_referrers link_stats_countries link_stats_devices])
    end

    it "passes the filter values as parameters" do
      query.requests.each_value do |request|
        expect(request[:query]).to include(
          kind: "HogQLQuery",
          values: { link_id: "42", environment: "production", days_before: 6 }
        )
        expect(request[:query][:query]).to include("{link_id}", "{environment}", "{days_before}", "event = 'link_clicked'")
      end
    end

    it "refuses an unknown range" do
      expect { described_class.new(link_id: 42, range: "1y", environment: "production") }.to raise_error(KeyError)
    end
  end

  describe "#map" do
    it "fills every day of the range, oldest first" do
      stats = query.map(empty_rows.merge(timeseries: [ [ "2026-12-05T00:00:00Z", 4 ], [ "2026-12-07", 1 ] ]))

      expect(stats.timeseries.first).to eq(date: "2026-12-01", clicks: 0)
      expect(stats.timeseries.last(3)).to eq([
        { date: "2026-12-05", clicks: 4 }, { date: "2026-12-06", clicks: 0 }, { date: "2026-12-07", clicks: 1 }
      ])
      expect(stats.timeseries.size).to eq(7)
    end

    it "returns zeros when there are no clicks" do
      stats = query.map(empty_rows)

      expect(stats).to have_attributes(range: "7d", total_clicks: 0, unique_visitors: 0, referrers: [], countries: [], devices: [], browsers: [])
    end

    it "labels a missing referring domain as direct" do
      stats = query.map(empty_rows.merge(referrers: [ [ "t.co", 2 ], [ nil, 1 ] ]))

      expect(stats.referrers).to eq([ { domain: "t.co", clicks: 2 }, { domain: "$direct", clicks: 1 } ])
    end

    it "keeps an unknown country as null" do
      stats = query.map(empty_rows.merge(countries: [ [ "", 3 ] ]))

      expect(stats.countries).to eq([ { code: nil, clicks: 3 } ])
    end

    it "splits the device and browser rows into two breakdowns, most clicks first" do
      rows = [ [ "Mobile", "Safari", 3 ], [ "Desktop", "Chrome", 4 ], [ "Mobile", "Chrome", 2 ], [ nil, nil, 1 ] ]

      stats = query.map(empty_rows.merge(devices: rows))

      expect(stats.devices).to eq([ { type: "Mobile", clicks: 5 }, { type: "Desktop", clicks: 4 }, { type: "Unknown", clicks: 1 } ])
      expect(stats.browsers).to eq([ { name: "Chrome", clicks: 6 }, { name: "Safari", clicks: 3 }, { name: "Unknown", clicks: 1 } ])
    end
  end
end
