class Api::V4::Burundi::ScreeningEpisodesController < Api::V4::Burundi::ChwRecordsController
  private

  def model
    ScreeningEpisode
  end

  def permitted_fields
    [:id, :patient_id, :chw_user_id, :community_area_id, :supervising_facility_id, :occurred_at,
      :location_type, :consent_version, :first_systolic, :first_diastolic, :second_systolic,
      :second_diastolic, :minutes_between_readings, :special_population, :workflow_outcome,
      :decision_rule_version, :decision_rule_approved, :referral_id, :follow_up_task_id,
      :created_at, :updated_at, :deleted_at, {danger_signs: [], reason_codes: []}]
  end

  # Clinicians at the supervising clinic can read screenings sent to them.
  def pull_scope
    if current_user.burundi_clinician?
      model.for_sync.where(supervising_facility_id: current_facility.id)
    else
      super
    end
  end
end
