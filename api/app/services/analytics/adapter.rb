module Analytics
  class Adapter
    def capture(event:, distinct_id:, timestamp:, properties:)
      raise NotImplementedError, "#{self.class.name} must implement #capture"
    end

    def link_stats(link, range)
      raise NotImplementedError, "#{self.class.name} must implement #link_stats"
    end
  end
end
