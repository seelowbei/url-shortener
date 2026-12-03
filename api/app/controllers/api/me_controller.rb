class Api::MeController < Api::BaseController
  prepend_before_action :no_store

  def show
    render json: UserResource.new(Current.user).serialize
  end
end
