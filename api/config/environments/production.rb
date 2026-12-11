require "active_support/core_ext/integer/time"

Rails.application.configure do
  # Settings specified here will take precedence over those in config/application.rb.

  # Code is not reloaded between requests.
  config.enable_reloading = false

  # Eager load code on boot for better performance and memory savings (ignored by Rake tasks).
  config.eager_load = true

  # Full error reports are disabled.
  config.consider_all_requests_local = false

  # Cache assets for far-future expiry since they are all digest stamped.
  config.public_file_server.headers = { "cache-control" => "public, max-age=#{1.year.to_i}" }

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  # config.asset_host = "http://assets.example.com"

  # kamal-proxy terminates TLS (Let's Encrypt) and forwards plain HTTP to the container.
  config.assume_ssl = true

  # Force all access to the app over SSL, use Strict-Transport-Security, and use secure cookies.
  config.force_ssl = true

  # kamal-proxy's health check calls /up over plain HTTP inside the VM, so it must not redirect.
  config.ssl_options = { redirect: { exclude: ->(request) { request.path == "/up" } } }

  # Log to STDOUT with the current request id as a default log tag.
  config.log_tags = [ :request_id ]
  config.logger   = ActiveSupport::TaggedLogging.logger(STDOUT)

  # Change to "debug" to log everything (including potentially personally-identifiable information!).
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")

  # Prevent health checks from clogging up the logs.
  config.silence_healthcheck_path = "/up"

  # Don't log any deprecations.
  config.active_support.report_deprecations = false

  # Replace the default in-process memory cache store with a durable alternative.
  config.cache_store = :solid_cache_store

  # Replace the default in-process and non-durable queuing backend for Active Job.
  config.active_job.queue_adapter = :solid_queue
  config.solid_queue.connects_to = { database: { writing: :queue } }
  # ClickJob arguments hold the visitor's raw IP, which must not outlive the job (or reach backups).
  config.solid_queue.preserve_finished_jobs = false

  config.action_mailer.delivery_method = :smtp
  config.action_mailer.raise_delivery_errors = true
  config.action_mailer.smtp_settings = {
    address: "in-v3.mailjet.com",
    port: 587,
    user_name: ENV.fetch("MAILJET_API_KEY"),
    password: ENV.fetch("MAILJET_SECRET_KEY"),
    authentication: :plain,
    enable_starttls: true,
    open_timeout: 5,
    read_timeout: 10
  }

  # Enable locale fallbacks for I18n (makes lookups for any locale fall back to
  # the I18n.default_locale when a translation cannot be found).
  config.i18n.fallbacks = true

  # Do not dump schema after migrations.
  config.active_record.dump_schema_after_migration = false

  # Only use :id for inspections in production.
  config.active_record.attributes_for_inspect = [ :id ]

  # Protect against DNS rebinding and other `Host` header attacks: only the short host
  # (go.cellow.space, or go-staging.cellow.space on staging) is served. fetch, not [], so a missing
  # SHORT_HOST stops the app booting (and the deploy's health check) instead of allowing every host.
  config.x.short_host = ENV.fetch("SHORT_HOST")
  config.hosts = [ config.x.short_host ]
  config.x.short_url_base = "https://#{config.x.short_host}"
  config.x.allowed_origins = ENV.fetch("ALLOWED_ORIGINS").split(",").map(&:strip).compact_blank
  config.x.app_origin = ENV.fetch("APP_ORIGIN")
  config.x.mail_from = ENV.fetch("MAIL_FROM")
  # Required, but an empty value turns the check off (the e2e container).
  config.x.safe_browsing_api_key = ENV.fetch("SAFE_BROWSING_API_KEY").presence

  # The __Host- prefix makes browsers require Secure, Path=/ and no Domain, so no subdomain can set it.
  config.x.session_cookie = "__Host-session_id"
  config.x.device_cookie = "__Host-device_id"

  # kamal-proxy's health check reaches the container by its internal address, not the short host.
  config.host_authorization = { exclude: ->(request) { request.path == "/up" } }
end
