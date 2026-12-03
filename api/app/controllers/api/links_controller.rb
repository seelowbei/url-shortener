class Api::LinksController < Api::BaseController
  allow_optional_authentication only: :create
  rate_limit to: 10, within: 1.minute, only: :create, by: :client_ip_digest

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
