Result = Data.define(:value, :error) do
  def self.success(value = nil)
    new(value:, error: nil)
  end

  def self.failure(error, value = nil)
    new(value:, error:)
  end

  def success?
    error.nil?
  end

  def failure?
    !success?
  end
end
