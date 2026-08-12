# frozen_string_literal: true

class Scheduler::QueueHealthScheduler
  include Sidekiq::Worker

  sidekiq_options retry: 0, lock: :until_executed, lock_ttl: 5.minutes.to_i

  def perform
    sampled_at = Time.now.utc

    rows = queue_rows(sampled_at)
    return if rows.empty?

    QueueHealthSample.insert_all(rows) # rubocop:disable Rails/SkipsModelValidations

    prune_expired_samples
  end

  private

  def queue_rows(sampled_at)
    scheduled = backlog_by_queue(scheduled_set)
    retries = backlog_by_queue(retry_set)
    busy = busy_by_queue

    Sidekiq::Queue.all.map do |queue|
      {
        queue_name: queue.name,
        depth: queue.size,
        latency: queue.latency,
        scheduled_backlog: scheduled.fetch(queue.name, 0),
        retry_backlog: retries.fetch(queue.name, 0),
        busy_workers: busy.fetch(queue.name, 0),
        pickup_latency_p95: pickup_latency_p95(queue.name),
        sampled_at: sampled_at,
        created_at: sampled_at,
        updated_at: sampled_at,
      }
    end
  end

  # Drains the observations Mastodon::QueueLatencyMiddleware records at job
  # pickup. Sidekiq::Queue#latency only reports the age of the oldest job still
  # waiting, which reads as zero the moment a queue drains -- even if every job
  # in the last minute waited a long time. The p95 of actual pickup times is the
  # figure that survives a bursty queue.
  def pickup_latency_p95(queue_name)
    observations = drain_observations(queue_name)
    return 0.0 if observations.empty?

    sorted = observations.sort
    index = ((sorted.size - 1) * 0.95).round

    sorted[index].round(2)
  end

  def drain_observations(queue_name)
    key = Mastodon::QueueLatencyMiddleware.observations_key(queue_name)

    raw, = RedisConnection.with do |redis|
      redis.multi do |transaction|
        transaction.lrange(key, 0, -1)
        transaction.del(key)
      end
    end

    Array(raw).map(&:to_f)
  rescue Redis::BaseError => e
    Rails.logger.error("Error while reading queue latency observations: #{e}")
    []
  end

  # Sidekiq's scheduled and retry sets are global rather than per-queue, so we
  # have to bucket their entries ourselves to attribute a backlog to a queue.
  def backlog_by_queue(set)
    set.each_with_object(Hash.new(0)) do |job, counts|
      counts[job.queue] += 1
    end
  rescue Redis::BaseError => e
    Rails.logger.error("Error while reading Sidekiq set: #{e}")
    {}
  end

  def busy_by_queue
    Sidekiq::WorkSet.new.each_with_object(Hash.new(0)) do |(_process, _thread, work), counts|
      counts[work.queue] += 1
    end
  rescue Redis::BaseError => e
    Rails.logger.error("Error while reading Sidekiq work set: #{e}")
    {}
  end

  def scheduled_set
    Sidekiq::ScheduledSet.new
  end

  def retry_set
    Sidekiq::RetrySet.new
  end

  def prune_expired_samples
    QueueHealthSample.prune!
  rescue ActiveRecord::StatementInvalid => e
    Rails.logger.error("Error while pruning queue health samples: #{e}")
  end
end
