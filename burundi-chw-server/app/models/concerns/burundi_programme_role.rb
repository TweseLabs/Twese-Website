# Burundi programme role on a user. Server-authoritative; sent to the app via
# GET /api/v4/burundi/me. nil means "legacy clinic user" (upstream behaviour).
module BurundiProgrammeRole
  extend ActiveSupport::Concern

  ROLES = %w[chw clinician field_coordinator program_admin].freeze

  included do
    validates :burundi_programme_role, inclusion: {in: ROLES}, allow_nil: true
  end

  def burundi_chw?
    burundi_programme_role == "chw"
  end

  def burundi_clinician?
    burundi_programme_role == "clinician"
  end

  def burundi_field_coordinator?
    burundi_programme_role == "field_coordinator"
  end
end
