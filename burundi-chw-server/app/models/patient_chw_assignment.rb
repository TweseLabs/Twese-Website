class PatientChwAssignment < ApplicationRecord
  include BurundiChwRecord

  STATUSES = %w[pending_server_confirmation active suspended ended].freeze
  END_REASONS = %w[reassigned transferred_out declined_chw_follow_up moved_away died].freeze
  CURRENT_STATUSES = %w[pending_server_confirmation active].freeze

  belongs_to :patient
  belongs_to :chw_user, class_name: "User"

  validates :status, inclusion: {in: STATUSES}
  validates :end_reason, inclusion: {in: END_REASONS}, allow_nil: true
  validates :assigned_at, presence: true

  scope :current, -> { where(status: CURRENT_STATUSES) }
  scope :active, -> { where(status: "active") }
end
