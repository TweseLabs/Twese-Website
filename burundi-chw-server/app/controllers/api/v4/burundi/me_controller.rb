# Tells the app the user's programme role (server-authoritative).
class Api::V4::Burundi::MeController < APIController
  def show
    render json: {
      id: current_user.id,
      burundi_programme_role: current_user.burundi_programme_role
    }, status: :ok
  end
end
