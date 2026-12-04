class ChwFollowUpTask < ApplicationRecord
  include BurundiChwRecord

  TYPES = %w[repeat_screening check_clinic_confirmation urgent_referral_check routine_follow_up rescreen].freeze
  STATUSES = %w[open completed cancelled].freeze

  belongs_to :patient
  belongs_to :chw_user, class_name: "User"

  validates :task_type, inclusion: {in: TYPES}
  validates :status, inclusion: {in: STATUSES}
  validates :due_date, presence: true
  validates :reschedule_count, numericality: {only_integer: true, greater_than_or_equal_to: 0}
end
