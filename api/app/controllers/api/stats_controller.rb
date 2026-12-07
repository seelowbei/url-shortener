class Api::StatsController < Api::BaseController
  include StatsRange

  def show
    link = Current.user.links.live.find_by!(code: params[:code])
    render json: StatsResource.new(Analytics.link_stats(link, range: stats_range)).serialize
  end
end
