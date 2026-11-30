# GET /:code: the redirect hot path (docs/spec/backend.md#redirect-hot-path-redirectscontrollershow).
#
# Inherits ActionController::API directly: no session, no cookies, no auth. One indexed lookup,
# nothing written to the links row and no third-party call, so a redirect never waits on anyone.
class RedirectsController < ActionController::API
  include ActionView::Rendering # API controllers don't render templates by default (pages/not_found)

  def show
    link = Link.live.select(:id, :code, :destination_url, :disabled_at, :flagged_at).find_by(code: params[:code])

    if link.nil? || link.disabled_at?
      render "pages/not_found", formats: :html, status: :not_found
    else
      expires_in 0
      redirect_to link.destination_url, status: :found, allow_other_host: true
    end
  end
end
