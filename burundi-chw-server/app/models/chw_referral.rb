# CHW -> clinic referral. The server is authoritative for status: it marks a
# referral "received" when it first arrives, and only clinicians may accept,
# record inability to contact, or complete. Mirrors ReferralStateMachine in the app.
class ChwReferral < ApplicationRecord
  include BurundiChwRecord

  PRIORITIES = %w[routine priority urgent].freeze
  STATUSES = %w[draft submitted_pending_sync received accepted completed unable_to_contact cancelled closed_unresolved].freeze
  TERMINAL = %w[completed cancelled closed_unresolved].freeze

  TRANSITIONS = {
    %w[draft submitted_pending_sync] => %w[chw],
    %w[draft cancelled] => %w[chw],
    %w[submitted_pending_sync cancelled] => %w[chw],
    %w[submitted_pending_sync received] => %w[server],
    %w[received accepted] => %w[clinician],
    %w[received unable_to_contact] => %w[clinician],
    %w[accepted unable_to_contact] => %w[clinician],
    %w[unable_to_contact accepted] => %w[clinician],
    %w[accepted completed] => %w[clinician],
    %w[received closed_unresolved] => %w[clinician field_coordinator],
    %w[accepted closed_unresolved] => %w[clinician field_coordinator],
    %w[unable_to_contact closed_unresolved] => %w[clinician field_coordinator]
  }.freeze

  belongs_to :patient
  belongs_to :source_user, class_name: "User"
  belongs_to :destination_facility, class_name: "Facility"
  has_many :status_events, class_name: "ChwReferralStatusEvent", dependent: :destroy

  validates :priority, inclusion: {in: PRIORITIES}
  validates :status, inclusion: {in: STATUSES}
  validates :requested_at, :due_date, presence: true

  # Returns nil when allowed, otherwise an error message.
  def self.transition_error(from, to, actor_role, outcome_code: nil)
    allowed = TRANSITIONS[[from, to]]
    return "no transition from #{from} to #{to}" if allowed.nil?
    return "#{actor_role} may not move a referral from #{from} to #{to}" unless allowed.include?(actor_role)
    return "completing a referral requires outcome_code" if to == "completed" && outcome_code.blank?
    nil
  end

  def record_transition!(from:, to:, actor:, actor_role:, at: Time.current)
    status_events.create!(from_status: from, to_status: to, actor_user_id: actor&.id, actor_role: actor_role, occurred_at: at)
  end
end
