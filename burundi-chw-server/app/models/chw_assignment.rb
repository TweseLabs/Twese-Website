class ChwAssignment < ApplicationRecord
  include BurundiChwRecord

  STATUSES = %w[pending_server_confirmation active suspended ended].freeze

  belongs_to :chw_user, class_name: "User"
  belongs_to :community_area
  belongs_to :supervising_facility, class_name: "Facility"

  validates :status, inclusion: {in: STATUSES}
  validates :start_date, presence: true

  scope :active_on, ->(date) {
    where(status: "active")
      .where("start_date <= ?", date)
      .where("end_date IS NULL OR end_date >= ?", date)
  }
end
