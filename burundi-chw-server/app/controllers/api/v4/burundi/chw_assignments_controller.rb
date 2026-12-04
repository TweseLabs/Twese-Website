class Api::V4::Burundi::ChwAssignmentsController < Api::V4::Burundi::BaseSyncController
  private

  def model
    ChwAssignment
  end

  def pull_scope
    if current_user.burundi_chw?
      model.for_sync.where(chw_user_id: current_user.id)
    elsif current_user.burundi_clinician?
      model.for_sync.where(supervising_facility_id: current_facility.id)
    else
      model.none
    end
  end
end
