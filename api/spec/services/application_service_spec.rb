require "rails_helper"

RSpec.describe ApplicationService do
  describe ".call" do
    let(:service) do
      Class.new(described_class) do
        def initialize(value, error: nil)
          @value = value
          @error = error
        end

        def call
          @error ? failure(@error, @value) : success(@value)
        end
      end
    end

    it "passes positional arguments to the service" do
      expect(service.call(:value)).to eq(Result.success(:value))
    end

    it "passes keyword arguments to the service" do
      expect(service.call(:value, error: :invalid)).to eq(Result.failure(:invalid, :value))
    end

    it "rejects arguments the service does not declare" do
      expect { service.call(:value, unknown: true) }.to raise_error(ArgumentError)
    end

    it "raises when the service does not implement #call" do
      expect { Class.new(described_class).call }.to raise_error(NotImplementedError)
    end
  end
end
