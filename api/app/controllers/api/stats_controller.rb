class Api::StatsController < Api::BaseController
  DEFAULT_RANGE = "30d"

  def show
    link = Current.user.links.live.find_by!(code: params[:code])
    render json: StatsResource.new(Analytics.link_stats(link, range:)).serialize
  end

  private
    def range
      value = params.fetch(:range, DEFAULT_RANGE)
      raise ActionController::ParameterMissing.new(:range) unless Analytics::RANGES.key?(value)

      value
    end
end
