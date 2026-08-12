# frozen_string_literal: true

# == Schema Information
#
# Table name: queue_health_samples
#
#  id                :bigint(8)        not null, primary key
#  busy_workers      :integer          default(0), not null
#  depth             :integer          default(0), not null
#  latency           :float            default(0.0), not null
#  pickup_latency_p95 :float           default(0.0), not null
#  queue_name        :string           not null
#  retry_backlog     :integer          default(0), not null
#  sampled_at        :datetime         not null
#  scheduled_backlog :integer          default(0), not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#

class QueueHealthSample < ApplicationRecord
  # Samples older than this are pruned by the vacuum scheduler. Two weeks is
  # enough to cover the 7-day window the admin dashboard graphs plus a full
  # week of comparison data for the previous-period delta.
  RETENTION_PERIOD = 14.days

  # A queue whose oldest job has been waiting longer than this is considered
  # backlogged for the purposes of the admin system check.
  BACKLOG_LATENCY_THRESHOLD = 5.minutes.to_f

  validates :queue_name, presence: true
  validates :depth, :scheduled_backlog, :retry_backlog, :busy_workers, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :latency, numericality: { greater_than_or_equal_to: 0 }
  validates :sampled_at, presence: true

  scope :recent, -> { order(sampled_at: :desc) }
  scope :for_queue, ->(name) { where(queue_name: name) }
  scope :sampled_between, ->(start_at, end_at) { where(sampled_at: start_at..end_at) }
  scope :backlogged, -> { where(latency: BACKLOG_LATENCY_THRESHOLD..) }

  def backlogged?
    latency >= BACKLOG_LATENCY_THRESHOLD
  end

  def saturated?
    busy_workers.positive? && depth.positive?
  end

  class << self
    # Most recent sample per queue, used by the admin dashboard and the
    # backlog system check. Uses DISTINCT ON so we get one row per queue
    # without pulling the whole retention window into memory.
    def latest_per_queue
      from(
        select('DISTINCT ON (queue_name) *')
          .order(:queue_name, sampled_at: :desc),
        :queue_health_samples
      ).order(:queue_name)
    end

    def prune!
      where(sampled_at: ...RETENTION_PERIOD.ago).in_batches.delete_all
    end
  end
end
