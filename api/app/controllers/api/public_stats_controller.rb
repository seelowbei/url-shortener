class Api::PublicStatsController < Api::BaseController
  include StatsRange

  allow_unauthenticated_access

  def show
    link = Link.public_stats.find_by!(code: params[:code])
    render json: {
      link: PublicLinkResource.new(link).serializable_hash,
      stats: StatsResource.new(Analytics.link_stats(link, range: stats_range)).serializable_hash
    }
  end
end
