# Shared rules for records a CHW creates about their own assigned patients
# (screenings, follow-up tasks, contacts): CHW role only, chw_user_id must be the
# caller, patient must be assigned to the caller.
class Api::V4::Burundi::ChwRecordsController < Api::V4::Burundi::BaseSyncController
  private

  def merge_one(attributes)
    return "only CHW accounts may submit #{model.model_name.human.pluralize.downcase}" unless current_user.burundi_chw?
    return "chw_user_id must be the submitting user" unless attributes["chw_user_id"] == current_user.id
    return "patient is not assigned to this CHW" unless chw_owns_patient?(attributes["patient_id"])

    existing = model.with_discarded.find_by(id: attributes["id"])
    return "record belongs to another user" if existing && existing.chw_user_id != current_user.id

    merge_record(attributes)
  end

  def pull_scope
    return model.none unless current_user.burundi_chw?
    model.for_sync.where(chw_user_id: current_user.id, patient_id: chw_patient_ids)
  end
end
