class Api::V4::Burundi::ChwFollowUpTasksController < Api::V4::Burundi::ChwRecordsController
  private

  def model
    ChwFollowUpTask
  end

  def permitted_fields
    [:id, :patient_id, :chw_user_id, :community_area_id, :task_type, :due_date, :status,
      :screening_episode_id, :referral_id, :completed_by_contact_id, :reschedule_count,
      :created_at, :updated_at, :deleted_at]
  end
end
