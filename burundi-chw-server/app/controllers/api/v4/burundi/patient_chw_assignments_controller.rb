# A CHW proposes an assignment (status pending_server_confirmation). The server
# decides: active if the CHW has an active area assignment today and no other CHW
# currently holds the patient; otherwise it stays pending for a coordinator.
class Api::V4::Burundi::PatientChwAssignmentsController < Api::V4::Burundi::BaseSyncController
  private

  def model
    PatientChwAssignment
  end

  def permitted_fields
    [:id, :patient_id, :chw_user_id, :community_area_id, :assigned_at, :status, :end_reason,
      :previous_assignment_id, :created_at, :updated_at, :deleted_at]
  end

  def merge_one(attributes)
    return "only CHW accounts may submit patient assignments" unless current_user.burundi_chw?
    return "chw_user_id must be the submitting user" unless attributes["chw_user_id"] == current_user.id

    existing = model.with_discarded.find_by(id: attributes["id"])
    return create_assignment(attributes) if existing.nil?
    return "assignment belongs to another user" if existing.chw_user_id != current_user.id

    # A CHW may only end their own assignment; activation is the server's decision.
    if attributes["status"] == "ended" && existing.status != "ended"
      return merge_record(attributes.slice("id", "status", "end_reason", "device_updated_at", "device_created_at",
        "patient_id", "chw_user_id", "assigned_at"))
    end
    nil # retries and other edits are idempotent no-ops
  end

  def create_assignment(attributes)
    taken = PatientChwAssignment.current
      .where(patient_id: attributes["patient_id"])
      .where.not(chw_user_id: current_user.id)
      .exists?
    return "patient is assigned to another CHW" if taken

    active_area = ChwAssignment.active_on(Date.current).where(chw_user_id: current_user.id).exists?
    status = active_area ? "active" : "pending_server_confirmation"
    merge_record(attributes.merge("status" => status))
  end

  def pull_scope
    return model.none unless current_user.burundi_chw?
    model.for_sync.where(chw_user_id: current_user.id)
  end
end
