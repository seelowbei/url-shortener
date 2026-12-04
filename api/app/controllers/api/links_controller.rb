class Api::LinksController < Api::BaseController
  allow_optional_authentication only: :create
  rate_limit to: 10, within: 1.minute, only: :create, by: :client_ip_digest, unless: :authenticated?
  rate_limit to: 60, within: 1.minute, only: :create, by: -> { rate_limit_digest(Current.user.id.to_s) }, name: "user", if: :authenticated?

  def index
    render_page(Current.user.links.live.order(created_at: :desc, id: :desc), LinkResource)
  end

  def show
    render json: LinkResource.new(find_link).serialize
  end

  def create
    result = Links::Create.call(url: link_params[:url], user: Current.user, custom_alias: link_params[:alias])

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

  private
    def find_link
      Current.user.links.live.find_by!(code: params[:code])
    end

    def update_params
      attributes = params.expect(link: %i[destination_url disabled stats_public]).to_h.symbolize_keys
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

    def link_params
      params.expect(link: [ :url, :alias ])
    end
end
