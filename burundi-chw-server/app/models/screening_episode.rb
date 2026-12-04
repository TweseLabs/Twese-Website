class ScreeningEpisode < ApplicationRecord
  include BurundiChwRecord

  LOCATION_TYPES = %w[household community_screening_point other].freeze
  SPECIAL_POPULATIONS = %w[none pregnant_or_postpartum under_18 unknown].freeze
  OUTCOMES = %w[normal_screening repeat_required clinical_confirmation_required urgent_clinical_assessment needs_clinician_review].freeze

  belongs_to :patient
  belongs_to :chw_user, class_name: "User"

  validates :location_type, inclusion: {in: LOCATION_TYPES}
  validates :special_population, inclusion: {in: SPECIAL_POPULATIONS}
  validates :workflow_outcome, inclusion: {in: OUTCOMES}
  validates :consent_version, :decision_rule_version, :occurred_at, presence: true
  validates :first_systolic, numericality: {only_integer: true, greater_than_or_equal_to: 70, less_than_or_equal_to: 300}
  validates :first_diastolic, numericality: {only_integer: true, greater_than_or_equal_to: 40, less_than_or_equal_to: 200}
  validates :second_systolic, numericality: {only_integer: true, greater_than_or_equal_to: 70, less_than_or_equal_to: 300}, allow_nil: true
  validates :second_diastolic, numericality: {only_integer: true, greater_than_or_equal_to: 40, less_than_or_equal_to: 200}, allow_nil: true
  validate :diastolic_below_systolic

  private

  def diastolic_below_systolic
    if first_systolic && first_diastolic && first_diastolic >= first_systolic
      errors.add(:first_diastolic, "must be below systolic")
    end
    if second_systolic && second_diastolic && second_diastolic >= second_systolic
      errors.add(:second_diastolic, "must be below systolic")
    end
  end
end
