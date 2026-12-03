class RequestLogger < Rails::Rack::Logger
  private
    def started_request_message(request)
      sprintf('Started %s "%s" at %s', request.raw_request_method, request.filtered_path, Time.now)
    end
end

Rails.application.config.middleware.swap Rails::Rack::Logger, RequestLogger, Rails.application.config.log_tags
Rails.application.config.action_dispatch.ip_spoofing_check = false
