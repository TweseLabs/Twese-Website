# Synthetic test data only.
FactoryBot.define do
  factory :community_area do
    id { SecureRandom.uuid }
    name { "Synthetic colline" }
    province { "Synthetic province" }
    commune { "Synthetic commune" }
    colline { "Synthetic colline" }
    active { true }
    device_created_at { Time.current }
    device_updated_at { Time.current }
  end

  factory :chw_assignment do
    id { SecureRandom.uuid }
    association :chw_user, factory: :user
    community_area
    supervising_facility { chw_user.facility }
    start_date { 1.month.ago.to_date }
    status { "active" }
    device_created_at { Time.current }
    device_updated_at { Time.current }
  end

  factory :patient_chw_assignment do
    id { SecureRandom.uuid }
    patient
    association :chw_user, factory: :user
    assigned_at { Time.current }
    status { "active" }
    device_created_at { Time.current }
    device_updated_at { Time.current }
  end

  factory :chw_referral do
    id { SecureRandom.uuid }
    patient
    association :source_user, factory: :user
    destination_facility { source_user.facility }
    priority { "urgent" }
    reason_codes { ["urgent_clinical_assessment"] }
    status { "received" }
    requested_at { Time.current }
    due_date { Date.current }
    device_created_at { Time.current }
    device_updated_at { Time.current }
  end
end
