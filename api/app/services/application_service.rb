class ApplicationService
  def self.call(*args, **kwargs)
    new(*args, **kwargs).call
  end

  def call
    raise NotImplementedError, "#{self.class.name} must implement #call"
  end

  private
    def success(value = nil)
      Result.success(value)
    end

    def failure(error, value = nil)
      Result.failure(error, value)
    end
end
