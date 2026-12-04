# CHW -> clinic referrals. Server-authoritative status:
# - On first receipt from the CHW the server records status "received" (it is
#   now in the destination clinic's queue) and keeps an append-only history.
# - Clinicians at the destination facility accept / record unable_to_contact /
#   complete (with outcome_code). CHWs cannot.
# - Retries of an already-received referral are idempotent no-ops.
class Api::V4::Burundi::ChwReferralsController < Api::V4::Burundi::BaseSyncController
  private

  def model
    ChwReferral
  end

  def permitted_fields
    [:id, :patient_id, :screening_episode_id, :source_user_id, :originating_area_id,
      :destination_facility_id, :priority, :status, :requested_at, :due_date, :acknowledged_at,
      :completed_at, :clinician_user_id, :outcome_code, :next_action_code,
      :created_at, :updated_at, :deleted_at, {reason_codes: []}]
  end

  def merge_one(attributes)
    existing = ChwReferral.with_discarded.find_by(id: attributes["id"])
    if current_user.burundi_chw?
      existing ? chw_update(existing, attributes) : chw_create(attributes)
    elsif current_user.burundi_clinician?
      return "referral not found" unless existing
      clinician_update(existing, attributes)
    else
      "your role may not submit referrals"
    end
  end

  def chw_create(attributes)
    return "source_user_id must be the submitting user" unless attributes["source_user_id"] == current_user.id
    return "patient is not assigned to this CHW" unless chw_owns_patient?(attributes["patient_id"])
    unless Facility.exists?(id: attributes["destination_facility_id"])
      return "destination facility does not exist"
    end

    incoming = attributes["status"]
    return "new referrals must be submitted_pending_sync or cancelled" unless %w[submitted_pending_sync cancelled].include?(incoming)

    now = Time.current
    final = incoming == "submitted_pending_sync" ? "received" : "cancelled"
    referral = ChwReferral.merge(attributes.merge(
      "status" => final,
      "received_at" => (final == "received" ? now : nil),
      "acknowledged_at" => nil, "completed_at" => nil, "clinician_user_id" => nil,
      "outcome_code" => nil, "next_action_code" => nil
    ))
    return referral.errors.full_messages.presence || ["invalid"] if referral.merge_status == :invalid

    referral.record_transition!(from: nil, to: incoming, actor: current_user, actor_role: "chw", at: attributes["requested_at"] || now)
    referral.record_transition!(from: incoming, to: "received", actor: nil, actor_role: "server", at: now) if final == "received"
    nil
  end

  def chw_update(existing, attributes)
    return "referral belongs to another user" unless existing.source_user_id == current_user.id
    incoming = attributes["status"]
    # Device retries carry the device-side status; the server already advanced it.
    return nil if incoming == existing.status || incoming == "submitted_pending_sync"

    error = ChwReferral.transition_error(existing.status, incoming, "chw")
    return error if error
    apply_transition(existing, incoming, "chw", attributes)
  end

  def clinician_update(existing, attributes)
    return "referral is for another facility" unless existing.destination_facility_id == current_facility.id
    incoming = attributes["status"]
    return nil if incoming == existing.status

    error = ChwReferral.transition_error(existing.status, incoming, "clinician", outcome_code: attributes["outcome_code"])
    return error if error
    apply_transition(existing, incoming, "clinician", attributes)
  end

  def apply_transition(referral, to, actor_role, attributes)
    now = Time.current
    from = referral.status
    changes = {status: to, device_updated_at: [attributes["device_updated_at"], referral.device_updated_at].compact.max}
    if actor_role == "clinician"
      changes[:clinician_user_id] = current_user.id
      changes[:acknowledged_at] = referral.acknowledged_at || now if %w[accepted unable_to_contact completed closed_unresolved].include?(to)
      changes[:completed_at] = now if to == "completed"
      changes[:outcome_code] = attributes["outcome_code"] if attributes["outcome_code"].present?
      changes[:next_action_code] = attributes["next_action_code"] if attributes["next_action_code"].present?
    end
    referral.update!(changes)
    referral.record_transition!(from: from, to: to, actor: current_user, actor_role: actor_role, at: now)
    nil
  end

  def pull_scope
    if current_user.burundi_chw?
      model.for_sync.where(source_user_id: current_user.id).or(model.for_sync.where(patient_id: chw_patient_ids))
    elsif current_user.burundi_clinician?
      model.for_sync.where(destination_facility_id: current_facility.id)
    else
      model.none
    end
  end
end
