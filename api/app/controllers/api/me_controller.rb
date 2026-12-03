class Api::MeController < Api::BaseController
  def show
    render json: UserResource.new(Current.user).serialize
  end
end
