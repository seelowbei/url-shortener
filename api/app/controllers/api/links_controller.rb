class Api::LinksController < Api::BaseController
  QR_MAX_AGE = 1.hour
  QR_MODULE_SIZE = 8
  QR_QUIET_ZONE = 4

  allow_optional_authentication only: :create
  rate_limit to: 10, within: 1.minute, only: :create, by: :client_ip_digest, unless: :authenticated?
  rate_limit to: 60, within: 1.minute, only: :create, by: -> { rate_limit_digest(Current.user.id.to_s) }, name: "user", if: :authenticated?

  def index
    links = Current.user.links.live
    render_page(
      links.order(created_at: :desc, id: :desc), LinkResource,
      summary: { clicks: links.sum(:clicks_count), active: links.active.count }
    )
  end

  def show
    render json: LinkResource.new(find_link).serialize
  end

  def create
    attributes = create_params
    result = Links::Create.call(
      url: attributes[:url], user: Current.user, custom_alias: attributes[:alias],
      analytics_enabled: attributes.fetch(:analytics_enabled, false)
    )

    if result.success?
      render json: LinkResource.new(result.value).serialize, status: :created
    else
      render_failure(result)
    end
  end

  def update
    result = Links::Update.call(find_link, update_params)

    if result.success?
      render json: LinkResource.new(result.value).serialize
    else
      render_failure(result, field_names: {})
    end
  end

  def destroy
    find_link.soft_delete!
    head :no_content
  end

  def qr
    return render_not_found unless request.format.svg?

    link = find_link
    expires_in QR_MAX_AGE
    render body: qr_svg(link.short_url), content_type: "image/svg+xml"
  end

  private
    def qr_svg(url)
      qrcode = RQRCode::QRCode.new(url)
      size = (qrcode.modules.size + (2 * QR_QUIET_ZONE)) * QR_MODULE_SIZE
      qrcode.as_svg(
        module_size: QR_MODULE_SIZE, offset: QR_QUIET_ZONE * QR_MODULE_SIZE, fill: "fff", color: "000",
        use_path: true, viewbox: true, svg_attributes: { width: size, height: size }
      )
    end

    def find_link
      Current.user.links.live.find_by!(code: params[:code])
    end

    def update_params
      attributes = params.expect(link: %i[destination_url disabled analytics_enabled]).to_h.symbolize_keys
      malformed = attributes.find { |name, value| !valid_update_value?(name, value) }&.first
      raise ActionController::ParameterMissing.new(malformed) if malformed

      attributes
    end

    def valid_update_value?(name, value)
      if name == :destination_url
        value.nil? || (value.is_a?(String) && value.valid_encoding?)
      else
        value == true || value == false
      end
    end

    def create_params
      attributes = params.expect(link: [ :url, :alias, :analytics_enabled ])
      unless attributes[:analytics_enabled].nil? || valid_update_value?(:analytics_enabled, attributes[:analytics_enabled])
        raise ActionController::ParameterMissing.new(:analytics_enabled)
      end

      attributes
    end
end
