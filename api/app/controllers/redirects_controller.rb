class RedirectsController < ActionController::API
  include ActionView::Rendering

  def show
    result = Links::FindForRedirect.call(params[:code])

    if result.success?
      no_store
      redirect_to result.value.destination_url, status: :found, allow_other_host: true
    else
      render "pages/not_found", formats: :html, status: :not_found
    end
  end
end
