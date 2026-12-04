# Burundi CHW programme tables. Purely additive: no existing table or row is changed,
# except a new nullable column on users for the programme role.
class CreateBurundiChwTables < ActiveRecord::Migration[6.1]
  def change
    add_column :users, :burundi_programme_role, :string, null: true

    create_table :community_areas, id: :uuid do |t|
      t.string :name, null: false
      t.string :province
      t.string :commune
      t.string :zone
      t.string :colline
      t.uuid :parent_area_id
      t.boolean :active, null: false, default: true
      t.datetime :device_created_at, null: false
      t.datetime :device_updated_at, null: false
      t.timestamps
      t.datetime :deleted_at
    end
    add_index :community_areas, :updated_at

    create_table :chw_assignments, id: :uuid do |t|
      t.uuid :chw_user_id, null: false
      t.uuid :community_area_id, null: false
      t.uuid :supervising_facility_id, null: false
      t.date :start_date, null: false
      t.date :end_date
      t.string :status, null: false
      t.datetime :device_created_at, null: false
      t.datetime :device_updated_at, null: false
      t.timestamps
      t.datetime :deleted_at
    end
    add_index :chw_assignments, :chw_user_id
    add_index :chw_assignments, :updated_at

    create_table :patient_chw_assignments, id: :uuid do |t|
      t.uuid :patient_id, null: false
      t.uuid :chw_user_id, null: false
      t.uuid :community_area_id
      t.datetime :assigned_at, null: false
      t.string :status, null: false
      t.string :end_reason
      t.uuid :previous_assignment_id
      t.datetime :device_created_at, null: false
      t.datetime :device_updated_at, null: false
      t.timestamps
      t.datetime :deleted_at
    end
    add_index :patient_chw_assignments, :patient_id
    add_index :patient_chw_assignments, [:chw_user_id, :status]
    add_index :patient_chw_assignments, :updated_at

    create_table :screening_episodes, id: :uuid do |t|
      t.uuid :patient_id, null: false
      t.uuid :chw_user_id, null: false
      t.uuid :community_area_id
      t.uuid :supervising_facility_id, null: false
      t.datetime :occurred_at, null: false
      t.string :location_type, null: false
      t.string :consent_version, null: false
      t.integer :first_systolic, null: false
      t.integer :first_diastolic, null: false
      t.integer :second_systolic
      t.integer :second_diastolic
      t.integer :minutes_between_readings
      t.string :danger_signs, array: true, null: false, default: []
      t.string :special_population, null: false
      t.string :workflow_outcome, null: false
      t.string :reason_codes, array: true, null: false, default: []
      t.string :decision_rule_version, null: false
      t.boolean :decision_rule_approved, null: false
      t.uuid :referral_id
      t.uuid :follow_up_task_id
      t.datetime :device_created_at, null: false
      t.datetime :device_updated_at, null: false
      t.timestamps
      t.datetime :deleted_at
    end
    add_index :screening_episodes, :patient_id
    add_index :screening_episodes, :chw_user_id
    add_index :screening_episodes, :supervising_facility_id
    add_index :screening_episodes, :updated_at

    create_table :chw_referrals, id: :uuid do |t|
      t.uuid :patient_id, null: false
      t.uuid :screening_episode_id
      t.uuid :source_user_id, null: false
      t.uuid :originating_area_id
      t.uuid :destination_facility_id, null: false
      t.string :priority, null: false
      t.string :reason_codes, array: true, null: false, default: []
      t.string :status, null: false
      t.datetime :requested_at, null: false
      t.date :due_date, null: false
      t.datetime :received_at
      t.datetime :acknowledged_at
      t.datetime :completed_at
      t.uuid :clinician_user_id
      t.string :outcome_code
      t.string :next_action_code
      t.datetime :device_created_at, null: false
      t.datetime :device_updated_at, null: false
      t.timestamps
      t.datetime :deleted_at
    end
    add_index :chw_referrals, :patient_id
    add_index :chw_referrals, :source_user_id
    add_index :chw_referrals, :destination_facility_id
    add_index :chw_referrals, :updated_at

    # Append-only, authoritative referral status history.
    create_table :chw_referral_status_events, id: :uuid do |t|
      t.uuid :chw_referral_id, null: false
      t.string :from_status
      t.string :to_status, null: false
      t.uuid :actor_user_id
      t.string :actor_role, null: false
      t.datetime :occurred_at, null: false
      t.timestamps
    end
    add_index :chw_referral_status_events, :chw_referral_id

    create_table :chw_follow_up_tasks, id: :uuid do |t|
      t.uuid :patient_id, null: false
      t.uuid :chw_user_id, null: false
      t.uuid :community_area_id
      t.string :task_type, null: false
      t.date :due_date, null: false
      t.string :status, null: false
      t.uuid :screening_episode_id
      t.uuid :referral_id
      t.uuid :completed_by_contact_id
      t.integer :reschedule_count, null: false, default: 0
      t.datetime :device_created_at, null: false
      t.datetime :device_updated_at, null: false
      t.timestamps
      t.datetime :deleted_at
    end
    add_index :chw_follow_up_tasks, :patient_id
    add_index :chw_follow_up_tasks, :chw_user_id
    add_index :chw_follow_up_tasks, :updated_at

    create_table :chw_contacts, id: :uuid do |t|
      t.uuid :patient_id, null: false
      t.uuid :chw_user_id, null: false
      t.uuid :task_id
      t.datetime :occurred_at, null: false
      t.string :contact_method, null: false
      t.string :contact_outcome, null: false
      t.integer :systolic
      t.integer :diastolic
      t.string :danger_signs, array: true, null: false, default: []
      t.string :reported_medicine_availability, null: false
      t.boolean :side_effect_concern
      t.date :next_due_date
      t.string :note
      t.datetime :device_created_at, null: false
      t.datetime :device_updated_at, null: false
      t.timestamps
      t.datetime :deleted_at
    end
    add_index :chw_contacts, :patient_id
    add_index :chw_contacts, :chw_user_id
    add_index :chw_contacts, :updated_at
  end
end
