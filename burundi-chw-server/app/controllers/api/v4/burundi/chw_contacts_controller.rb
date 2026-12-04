class Api::V4::Burundi::ChwContactsController < Api::V4::Burundi::ChwRecordsController
  private

  def model
    ChwContact
  end

  def permitted_fields
    [:id, :patient_id, :chw_user_id, :task_id, :occurred_at, :contact_method, :contact_outcome,
      :systolic, :diastolic, :reported_medicine_availability, :side_effect_concern, :next_due_date,
      :note, :created_at, :updated_at, :deleted_at, {danger_signs: []}]
  end
end
