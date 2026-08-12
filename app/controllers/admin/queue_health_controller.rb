# frozen_string_literal: true

module Admin
  class QueueHealthController < BaseController
    def index
      authorize :queue_health, :index?

      @samples = QueueHealthSample.latest_per_queue.to_a
      @backlogged_queues = @samples.select(&:backlogged?)
      @newest_sample_at = @samples.map(&:sampled_at).max
      @time_period = (6.days.ago.to_date...Time.now.utc.to_date)
    end
  end
end
