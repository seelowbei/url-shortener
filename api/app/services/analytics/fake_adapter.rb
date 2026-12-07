module Analytics
  class FakeAdapter < Adapter
    REFERRERS = %w[$direct t.co www.google.com news.ycombinator.com www.linkedin.com].freeze
    COUNTRIES = %w[US SG GB DE IN JP].freeze
    DEVICES = %w[Desktop Mobile Tablet].freeze
    BROWSERS = %w[Chrome Safari Firefox Edge].freeze

    def capture(event:, distinct_id:, timestamp:, properties:)
      nil
    end

    def link_stats(link, range)
      random = Random.new(link.id)
      today = Time.now.utc.to_date
      days = RANGES.fetch(range)
      timeseries = ((today - (days - 1))..today).map { |date| { date: date.iso8601, clicks: random.rand(0..40) } }
      total = timeseries.sum { |day| day[:clicks] }

      LinkStats.new(
        range:,
        total_clicks: total,
        unique_visitors: (total * 0.8).round,
        timeseries:,
        referrers: split(total, REFERRERS, random).map { |domain, clicks| { domain:, clicks: } },
        countries: split(total, COUNTRIES, random).map { |code, clicks| { code:, clicks: } },
        devices: split(total, DEVICES, random).map { |type, clicks| { type:, clicks: } },
        browsers: split(total, BROWSERS, random).map { |name, clicks| { name:, clicks: } }
      )
    end

    private
      def split(total, names, random)
        weights = names.map { random.rand(1..10) }
        counts = weights.map { |weight| total * weight / weights.sum }
        counts[0] += total - counts.sum
        names.zip(counts).reject { |_name, clicks| clicks.zero? }.sort_by { |name, clicks| [ -clicks, name ] }
      end
  end
end
