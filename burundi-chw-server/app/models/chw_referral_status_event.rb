class ChwReferralStatusEvent < ActiveRecord::Base
  belongs_to :chw_referral

  validates :to_status, :actor_role, :occurred_at, presence: true

  def readonly?
    persisted? # append-only
  end
end
