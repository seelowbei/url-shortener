class Api::LinksController < Api::BaseController
  allow_optional_authentication only: :create
  rate_limit to: 10, within: 1.minute, only: :create, by: :client_ip_digest, unless: :authenticated?
  rate_limit to: 60, within: 1.minute, only: :create, by: -> { rate_limit_digest(Current.user.id.to_s) }, name: "user", if: :authenticated?

  def index
    render_page(Current.user.links.live.order(created_at: :desc, id: :desc), LinkResource)
  end

  def show
    render json: LinkResource.new(Current.user.links.live.find_by!(code: params[:code])).serialize
  end

  def create
    result = Links::Create.call(url: link_params[:url], user: Current.user, custom_alias: link_params[:alias])

    if result.success?
      render json: LinkResource.new(result.value).serialize, status: :created
    else
      render_failure(result)
    end
  end

  private
    def link_params
      params.expect(link: [ :url, :alias ])
    end
end
