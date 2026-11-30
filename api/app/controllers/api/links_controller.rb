class Api::LinksController < Api::BaseController
  # The IP is hashed because the key is stored in Solid Cache, and no raw IP may be stored.
  rate_limit to: 10, within: 1.minute, only: :create, by: -> { Digest::SHA256.hexdigest(request.remote_ip) }

  def create
    result = Links::Create.call(url: link_params[:url], custom_alias: link_params[:alias])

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
