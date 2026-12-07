class Api::BaseController < ApplicationController
  include ActionController::Cookies
  include Authentication
  include ClientIp
  include Pagy::Method

  STATE_CHANGING_METHODS = %w[POST PATCH PUT DELETE].freeze
  RATE_LIMIT_SALT = "rate limit"
  IPV6_RATE_LIMIT_PREFIX = 64
  PAGE_SIZE = 25
  API_FIELD_NAMES = { destination_url: :url, code: :alias }.freeze

  rescue_from StandardError, with: :render_internal_error
  rescue_from ActiveRecord::RecordNotFound, with: :render_not_found
  rescue_from ActiveRecord::RecordInvalid, with: ->(error) { render_invalid(error.record) }
  rescue_from ActionController::ParameterMissing, with: :render_missing_parameter
  rescue_from ActionController::BadRequest, ActionDispatch::Http::Parameters::ParseError, with: :render_malformed_body
  rescue_from ActionController::TooManyRequests, with: :render_rate_limited
  rescue_from Analytics::Unavailable, with: :render_analytics_unavailable

  prepend_before_action :verify_json_body, if: -> { request.method.in?(STATE_CHANGING_METHODS) }
  prepend_before_action :verify_origin, if: -> { request.method.in?(STATE_CHANGING_METHODS) }

  private
    def process_action(*args)
      super
    rescue ActionController::BadRequest
      render_malformed_body
    end

    def verify_origin
      render_error :forbidden, :invalid_origin unless allowed_origin?
    end

    def verify_json_body
      return if request.media_type == "application/json" || request.raw_post.empty?

      render_error :unsupported_media_type, :unsupported_media_type
    end

    def allowed_origin?
      Rails.configuration.x.allowed_origins.any? do |allowed|
        pattern = Regexp.escape(allowed).gsub("\\*", "[a-z0-9-]+")
        /\A#{pattern}\z/i.match?(request.origin)
      end
    end

    def client_ip_digest
      rate_limit_digest(rate_limit_network(client_ip))
    end

    def rate_limit_network(ip)
      address = IPAddr.new(ip).native
      address.ipv6? ? address.mask(IPV6_RATE_LIMIT_PREFIX).to_s : address.to_s
    rescue IPAddr::Error, ArgumentError
      ip.to_s
    end

    def account_rate_limit_digest(email)
      user = User.find_by(email:)
      rate_limit_digest(known_device_for?(user) ? "#{email}:#{known_device_id}" : email)
    end

    def rate_limit_digest(value)
      key = Rails.application.key_generator.generate_key(RATE_LIMIT_SALT, 32)
      OpenSSL::HMAC.hexdigest("SHA256", key, value)
    end

    def render_page(collection, resource, **extra)
      page, records = pagy(collection, limit: PAGE_SIZE)
      render json: {
        data: resource.new(records).serializable_hash,
        meta: { page: page.page, pages: page.pages, count: page.count },
        **extra
      }
    end

    def render_failure(result, field_names: API_FIELD_NAMES)
      case result.error
      when :invalid then render_invalid(result.value, field_names:)
      when :alias_taken then render_invalid(result.value, code: :alias_taken, field_names:)
      when :unsafe_url then render_invalid(result.value, code: :unsafe_url, field_names:)
      when :tracking_limit_reached then render_invalid(result.value, code: :tracking_limit_reached, field_names:)
      when :invalid_token then render_error :unprocessable_content, :invalid_token
      when :confirmation_failed then render_error :unprocessable_content, :confirmation_failed
      when :unavailable then render_error :service_unavailable, :google_unavailable
      else raise ArgumentError, "unhandled Result error: #{result.error.inspect}"
      end
    end

    def render_invalid(record, code: :validation_failed, field_names: API_FIELD_NAMES)
      fields = record.errors.to_hash.transform_keys { |attribute| field_names.fetch(attribute, attribute) }
      render_error :unprocessable_content, code, fields:
    end

    def render_not_found
      render_error :not_found, :not_found
    end

    def render_missing_parameter(error)
      render_error :bad_request, :bad_request, message: error_message(:missing_parameter, param: error.param)
    end

    def render_malformed_body
      render_error :bad_request, :bad_request, message: error_message(:malformed_body)
    end

    def render_rate_limited
      render_error :too_many_requests, :rate_limited
    end

    def render_analytics_unavailable(error)
      Rails.logger.warn("[api] #{error.class}: #{error.message}")
      Sentry.capture_exception(error)
      render_error :service_unavailable, :analytics_unavailable
    end

    def render_internal_error(error)
      Rails.logger.error("[api] #{error.class}: #{error.message}")
      Sentry.capture_exception(error)
      render_error :internal_server_error, :internal_error
    end

    def render_error(status, code, message: error_message(code), fields: nil)
      render json: { error: { code:, message:, fields: } }, status:
    end

    def error_message(key, **options)
      I18n.t(key, scope: "api.errors", **options)
    end
end
