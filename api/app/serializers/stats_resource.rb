class StatsResource
  include Alba::Resource

  attributes :range, :total_clicks, :unique_visitors, :timeseries, :referrers, :countries, :devices, :browsers
end
