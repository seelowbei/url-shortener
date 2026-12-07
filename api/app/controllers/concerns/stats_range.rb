module StatsRange
  DEFAULT_RANGE = "30d"

  private
    def stats_range
      value = params.fetch(:range, DEFAULT_RANGE)
      raise ActionController::ParameterMissing.new(:range) unless Analytics::RANGES.key?(value)

      value
    end
end
