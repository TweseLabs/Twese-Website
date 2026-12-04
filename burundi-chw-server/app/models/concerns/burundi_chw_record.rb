# Shared behaviour for Burundi CHW sync records: last-writer-wins merge on
# device_updated_at (upstream Mergeable) and soft-delete aware sync scope.
module BurundiChwRecord
  extend ActiveSupport::Concern

  included do
    include Mergeable
    scope :for_sync, -> { with_discarded }
    validates :device_created_at, presence: true
    validates :device_updated_at, presence: true
  end
end
