class RedirectsController < ActionController::API
  include ActionView::Rendering # ActionController::API can't render templates without it.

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
