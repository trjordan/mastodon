# frozen_string_literal: true

# Tracks how far behind the recurring maintenance jobs are running. Unlike
# queue latency, which measures the oldest job sitting in a queue, this
# measures the size of the scheduled set waiting to be enqueued at all --
# the signal that periodic work (vacuum, indexing, stats refresh) is
# silently slipping.
class Admin::Metrics::Measure::ScheduledJobLagMeasure < Admin::Metrics::Measure::BaseMeasure
  MAINTENANCE_QUEUES = %w(scheduler pull).freeze

  def key
    'scheduled_job_lag'
  end

  def unit
    'jobs'
  end

  def total_in_time_range?
    false
  end

  protected

  def perform_total_query
    peak_backlog_for(time_period)
  end

  def perform_previous_total_query
    peak_backlog_for(previous_time_period)
  end

  def perform_data_query
    dates_and_values.map do |date, value|
      { date: date.to_time(:utc).iso8601, value: value.to_s }
    end
  end

  private

  def peak_backlog_for(period)
    maintenance_samples
      .sampled_between(period.first.beginning_of_day, period.last.end_of_day)
      .maximum(:scheduled_backlog)
      .to_i
  end

  def maintenance_samples
    QueueHealthSample.where(queue_name: MAINTENANCE_QUEUES)
  end

  def dates_and_values
    daily_peaks.to_h do |row|
      [row.day.to_date, row.peak.to_i]
    end.then { |peaks| fill_gaps(peaks) }
  end

  def daily_peaks
    maintenance_samples
      .sampled_between(@start_at.beginning_of_day, @end_at.end_of_day)
      .select("date_trunc('day', sampled_at) AS day, MAX(scheduled_backlog) AS peak")
      .group('day')
      .order('day')
  end

  def fill_gaps(peaks)
    time_period.to_h { |date| [date, peaks.fetch(date, 0)] }
  end
end
