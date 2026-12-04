class Api::V4::Burundi::CommunityAreasController < Api::V4::Burundi::BaseSyncController
  private

  def model
    CommunityArea
  end

  def pull_scope
    ids = if current_user.burundi_chw?
      ChwAssignment.where(chw_user_id: current_user.id).select(:community_area_id)
    elsif current_user.burundi_clinician?
      ChwAssignment.where(supervising_facility_id: current_facility.id).select(:community_area_id)
    end
    ids ? model.for_sync.where(id: ids) : model.none
  end
end
