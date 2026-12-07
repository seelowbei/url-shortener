module Analytics
  class StatsQuery
    TOP_LIMIT = 10
    UNKNOWN = "Unknown"
    DIRECT = "$direct"

    FILTER = <<~HOGQL.squish
      event = 'link_clicked'
      AND toString(properties.link_id) = {link_id}
      AND properties.environment = {environment}
      AND timestamp >= toStartOfDay(now()) - toIntervalDay({days_before})
    HOGQL

    QUERIES = {
      totals: "SELECT count(), count(DISTINCT distinct_id) FROM events WHERE #{FILTER}",
      timeseries: "SELECT toStartOfDay(timestamp) AS day, count() FROM events WHERE #{FILTER} " \
        "GROUP BY day ORDER BY day",
      referrers: "SELECT properties.$referring_domain AS domain, count() AS clicks FROM events WHERE #{FILTER} " \
        "GROUP BY domain ORDER BY clicks DESC, domain LIMIT #{TOP_LIMIT}",
      countries: "SELECT properties.$geoip_country_code AS country, count() AS clicks FROM events WHERE #{FILTER} " \
        "GROUP BY country ORDER BY clicks DESC, country LIMIT #{TOP_LIMIT}",
      devices: "SELECT properties.$device_type AS device, properties.$browser AS browser, count() AS clicks " \
        "FROM events WHERE #{FILTER} GROUP BY device, browser"
    }.freeze

    def initialize(link_id:, range:, environment:, today: Time.now.utc.to_date)
      @link_id = link_id
      @range = range
      @days = RANGES.fetch(range)
      @environment = environment
      @today = today
    end

    def requests
      values = { link_id: link_id.to_s, environment:, days_before: days - 1 }
      QUERIES.to_h do |name, query|
        [ name, { query: { kind: "HogQLQuery", query:, values: }, name: "link_stats_#{name}" } ]
      end
    end

    def map(rows)
      total_clicks, unique_visitors = rows.fetch(:totals).first || [ 0, 0 ]
      devices = rows.fetch(:devices)

      LinkStats.new(
        range:,
        total_clicks: total_clicks.to_i,
        unique_visitors: unique_visitors.to_i,
        timeseries: timeseries(rows.fetch(:timeseries)),
        referrers: rows.fetch(:referrers).map { |domain, clicks| { domain: domain.presence || DIRECT, clicks: } },
        countries: rows.fetch(:countries).map { |code, clicks| { code: code.presence, clicks: } },
        devices: top(devices) { |device, _browser| device }.map { |type, clicks| { type:, clicks: } },
        browsers: top(devices) { |_device, browser| browser }.map { |name, clicks| { name:, clicks: } }
      )
    end

    private
      attr_reader :link_id, :range, :days, :environment, :today

      def timeseries(rows)
        clicks_by_date = rows.to_h { |day, clicks| [ Date.parse(day.to_s), clicks ] }
        ((today - (days - 1))..today).map do |date|
          { date: date.iso8601, clicks: clicks_by_date.fetch(date, 0) }
        end
      end

      def top(rows)
        rows.each_with_object(Hash.new(0)) { |(device, browser, clicks), totals| totals[yield(device, browser).presence || UNKNOWN] += clicks }
          .sort_by { |name, clicks| [ -clicks, name ] }
          .first(TOP_LIMIT)
      end
  end
end
