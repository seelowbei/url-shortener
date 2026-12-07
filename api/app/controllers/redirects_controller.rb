class RedirectsController < ActionController::API
  include ActionView::Rendering
  include ClientIp

  def show
    result = Links::FindForRedirect.call(params[:code])

    if result.failure?
      render "pages/not_found", formats: :html, status: :not_found
    elsif result.value.flagged_at?
      no_store
      render "pages/interstitial", formats: :html, locals: { link: result.value }
    else
      record_click(result.value)
      no_store
      redirect_to result.value.destination_url, status: :found, allow_other_host: true
    end
  end

  def stats
    no_store
    redirect_to "#{Rails.configuration.x.app_origin}/stats/#{params[:code]}", status: :found, allow_other_host: true
  end

  private
    def record_click(link)
      ip = client_ip
      user_agent = header_text(request.user_agent)
      return if Visitor.new(ip:, user_agent:).bot?

      ClickJob.perform_later(
        link_id: link.id, link_code: link.code, occurred_at: Time.current,
        ip:, user_agent:, referrer: header_text(request.referer)
      )
    end

    def header_text(value)
      value.to_s.dup.force_encoding(Encoding::UTF_8).scrub.truncate_bytes(1024, omission: "")
    end
end
