module Analytics
  class Adapter
    def capture(event:, distinct_id:, timestamp:, properties:)
      raise NotImplementedError, "#{self.class.name} must implement #capture"
    end
  end
end
