class CommunityArea < ApplicationRecord
  include BurundiChwRecord

  validates :name, presence: true
end
