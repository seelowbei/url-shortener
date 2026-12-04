class Api::NotFoundController < Api::BaseController
  allow_unauthenticated_access
  skip_before_action :verify_origin, :verify_json_body

  def show
    render_not_found
  end
end
