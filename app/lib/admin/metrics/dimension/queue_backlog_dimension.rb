# frozen_string_literal: true

# Breaks the current backlog down by queue, so an operator can see at a glance
# which queue is responsible for a spike in overall job latency.
class Admin::Metrics::Dimension::QueueBacklogDimension < Admin::Metrics::Dimension::BaseDimension
  def key
    'queue_backlog'
  end

  protected

  def perform_query
    latest_samples.map do |sample|
      {
        key: sample.queue_name,
        human_key: sample.queue_name,
        value: sample.depth.to_s,
        human_value: human_value_for(sample),
      }
    end
  end

  private

  def latest_samples
    QueueHealthSample
      .latest_per_queue
      .sort_by { |sample| -sample.depth }
      .first(@limit || 10)
  end

  def human_value_for(sample)
    I18n.t(
      'admin.queue_health.dimension_value',
      count: sample.depth,
      latency: human_latency_for(sample)
    )
  end

  def human_latency_for(sample)
    ActiveSupport::Duration.build(sample.latency.round).inspect
  end
end
