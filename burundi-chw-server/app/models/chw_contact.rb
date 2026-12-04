class ChwContact < ApplicationRecord
  include BurundiChwRecord

  METHODS = %w[home_visit phone_call community_point].freeze
  OUTCOMES = %w[reached not_at_home phone_unreachable declined transferred_out moved_away].freeze
  MEDICINE = %w[has_taking has_not_taking ran_out could_not_get not_on_medicine not_asked].freeze

  belongs_to :patient
  belongs_to :chw_user, class_name: "User"

  validates :contact_method, inclusion: {in: METHODS}
  validates :contact_outcome, inclusion: {in: OUTCOMES}
  validates :reported_medicine_availability, inclusion: {in: MEDICINE}
  validates :occurred_at, presence: true
  validates :note, length: {maximum: 280}
  validates :systolic, numericality: {only_integer: true, greater_than_or_equal_to: 70, less_than_or_equal_to: 300}, allow_nil: true
  validates :diastolic, numericality: {only_integer: true, greater_than_or_equal_to: 40, less_than_or_equal_to: 200}, allow_nil: true
end
