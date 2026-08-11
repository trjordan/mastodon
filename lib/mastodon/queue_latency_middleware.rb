# frozen_string_literal: true

# Records how long each job waited in its queue before a worker picked it up.
# Sidekiq::Queue#latency only reports the age of the oldest job still waiting,
# which goes blind exactly when a queue drains in bursts; measuring at pickup
# time gives us the distribution instead of the worst case.
class Mastodon::QueueLatencyMiddleware
  # Ceiling on how many observations a single sampling interval may accumulate,
  # so a burst on one queue can't grow the list without bound between drains.
  MAX_OBSERVATIONS = 1_000

  OBSERVATION_TTL = 1.hour.to_i

  # Scheduler::QueueHealthScheduler drains this key once a minute and records
  # the p95 onto the sample, so the list only ever holds one sampling interval
  # of observations.
  def self.observations_key(queue)
    "queue_latency:#{queue}"
  end

  def call(_worker, job, queue)
    record_latency(queue, job)

    yield
  end

  private

  def record_latency(queue, job)
    enqueued_at = job['enqueued_at']
    return if enqueued_at.blank?

    latency = Time.now.to_f - enqueued_at.to_f
    return if latency.negative?

    key = self.class.observations_key(queue)

    RedisConnection.with do |redis|
      redis.pipelined do |pipeline|
        pipeline.lpush(key, latency)
        pipeline.ltrim(key, 0, MAX_OBSERVATIONS - 1)
        pipeline.expire(key, OBSERVATION_TTL)
      end
    end
  rescue Redis::BaseError => e
    # Instrumentation must never take down the job it is measuring.
    Rails.logger.error("Error while recording queue latency: #{e}")
  end

end
