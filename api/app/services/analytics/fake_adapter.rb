module Analytics
  class FakeAdapter < Adapter
    def capture(event:, distinct_id:, timestamp:, properties:)
      nil
    end
  end
end
