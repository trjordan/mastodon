# frozen_string_literal: true

# Warns an administrator when a Sidekiq queue has been sitting behind for long
# enough that recurring maintenance work is no longer keeping up. Relies on the
# samples recorded by Scheduler::QueueHealthScheduler rather than reading Redis
# directly, so a dashboard page load stays cheap.
class Admin::SystemCheck::QueueBacklogCheck < Admin::SystemCheck::BaseCheck
  # A sample older than this tells us the sampler itself is not running, in
  # which case we have nothing useful to say and stay quiet.
  SAMPLE_FRESHNESS_WINDOW = 15.minutes

  def skip?
    !current_user.can?(:view_devops) || stale_samples?
  end

  def pass?
    backlogged_queues.empty?
  end

  def message
    Admin::SystemCheck::Message.new(
      :queue_backlog_check,
      backlogged_queues.join(', '),
      admin_queue_health_path
    )
  end

  private

  def backlogged_queues
    @backlogged_queues ||= latest_samples.select(&:backlogged?).map(&:queue_name).sort
  end

  def latest_samples
    @latest_samples ||= QueueHealthSample.latest_per_queue.to_a
  end

  def stale_samples?
    newest_sample_at.nil? || newest_sample_at < SAMPLE_FRESHNESS_WINDOW.ago
  end

  def newest_sample_at
    @newest_sample_at ||= QueueHealthSample.maximum(:sampled_at)
  end

  def admin_queue_health_path
    Rails.application.routes.url_helpers.admin_queue_health_path
  end
end
