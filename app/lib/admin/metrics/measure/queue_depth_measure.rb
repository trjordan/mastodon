# frozen_string_literal: true

class Admin::Metrics::Measure::QueueDepthMeasure < Admin::Metrics::Measure::BaseMeasure
  def self.with_params?
    true
  end

  def key
    'queue_depth'
  end

  def unit
    'jobs'
  end

  def total_in_time_range?
    false
  end

  protected

  def perform_total_query
    peak_depth_for(time_period)
  end

  def perform_previous_total_query
    peak_depth_for(previous_time_period)
  end

  def perform_data_query
    dates_and_values.map do |date, value|
      { date: date.to_time(:utc).iso8601, value: value.to_s }
    end
  end

  def params
    @params.permit(:queue_name)
  end

  private

  def queue_name
    params[:queue_name].presence || 'default'
  end

  def peak_depth_for(period)
    QueueHealthSample
      .for_queue(queue_name)
      .sampled_between(period.first.beginning_of_day, period.last.end_of_day)
      .maximum(:depth)
      .to_i
  end

  def dates_and_values
    daily_peaks.to_h do |row|
      [row.day.to_date, row.peak.to_i]
    end.then { |peaks| fill_gaps(peaks) }
  end

  def daily_peaks
    QueueHealthSample
      .for_queue(queue_name)
      .sampled_between(@start_at.beginning_of_day, @end_at.end_of_day)
      .select("date_trunc('day', sampled_at) AS day, MAX(depth) AS peak")
      .group('day')
      .order('day')
  end

  def fill_gaps(peaks)
    time_period.to_h { |date| [date, peaks.fetch(date, 0)] }
  end
end
