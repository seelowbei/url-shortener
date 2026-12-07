require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
# require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
# require "action_mailbox/engine"
# require "action_text/engine"
require "action_view/railtie"
# require "action_cable/engine"
# require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Api
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # Only loads a smaller set of middleware suitable for API only apps.
    # Middleware like session, flash, cookies can be added back manually.
    # Skip views, helpers and assets when generating a new resource.
    config.api_only = true
    config.middleware.use ActionDispatch::Cookies

    config.x.short_host = ENV.fetch("SHORT_HOST", "localhost")
    config.x.short_url_base = "http://#{config.x.short_host}:3000"
    config.x.allowed_origins = ENV.fetch("ALLOWED_ORIGINS", "http://localhost:3001")
      .split(",").map(&:strip).compact_blank
    config.x.api_proxy_token = ENV.fetch("API_PROXY_TOKEN", nil)
    config.x.session_cookie = "session_id"
    config.x.device_cookie = "device_id"
    config.x.app_origin = ENV.fetch("APP_ORIGIN", "http://localhost:3001")
    config.x.mail_from = ENV.fetch("MAIL_FROM", "no-reply@localhost")
    config.x.google_client_id = ENV["GOOGLE_CLIENT_ID"].presence
    config.x.app_env = ENV.fetch("APP_ENV", Rails.env)
    config.x.unlimited_tracking_emails = ENV.fetch("UNLIMITED_TRACKING_EMAILS", "")
      .split(",").map { |email| email.strip.downcase }.compact_blank
    config.x.analytics_adapter = ENV.fetch("ANALYTICS_ADAPTER", "fake")
    config.x.posthog_project_api_key = ENV["POSTHOG_PROJECT_API_KEY"].presence
    config.x.posthog_host = ENV.fetch("POSTHOG_HOST", "https://us.i.posthog.com")
    config.x.posthog_query_host = ENV.fetch("POSTHOG_QUERY_HOST", "https://us.posthog.com")
    config.x.posthog_secret_api_key = ENV["POSTHOG_SECRET_API_KEY"].presence
    config.x.posthog_project_id = ENV["POSTHOG_PROJECT_ID"].presence
    config.x.safe_browsing_api_key = ENV["SAFE_BROWSING_API_KEY"].presence

    config.action_mailer.deliver_later_queue_name = "mailers"
  end
end
