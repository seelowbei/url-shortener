module Links
  class Update < ApplicationService
    def initialize(link, attributes)
      @link = link
      @attributes = attributes
    end

    def call
      link.assign_attributes(attributes)
      link.reset_scan if link.will_save_change_to_destination_url?
      link.save ? success(link) : failure(:invalid, link)
    end

    private
      attr_reader :link, :attributes
  end
end
