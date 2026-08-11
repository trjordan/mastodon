# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::Metrics::Measure::ScheduledJobLagMeasure do
  subject { described_class.new(start_at, end_at, nil) }

  let(:start_at) { 2.days.ago }
  let(:end_at)   { Time.now.utc }

  before do
    Fabricate(:queue_health_sample, queue_name: 'scheduler', scheduled_backlog: 12, sampled_at: 1.day.ago)
    Fabricate(:queue_health_sample, queue_name: 'pull', scheduled_backlog: 40, sampled_at: 1.day.ago)
    Fabricate(:queue_health_sample, queue_name: 'default', scheduled_backlog: 5_000, sampled_at: 1.day.ago)
  end

  describe '#key' do
    it 'returns the expected key' do
      expect(subject.key).to eq 'scheduled_job_lag'
    end
  end

  describe '#total' do
    it 'returns the peak backlog across maintenance queues' do
      expect(subject.total).to eq 40
    end

    it 'ignores queues that do not carry recurring work' do
      expect(subject.total).to_not eq 5_000
    end
  end

  describe '#data' do
    it 'returns one point per day in the period' do
      expect(subject.data.size).to eq 3
    end

    it 'returns zero on days with no maintenance samples' do
      expect(subject.data.last[:value]).to eq '0'
    end
  end

  describe 'MAINTENANCE_QUEUES' do
    it 'covers the queues that carry recurring work' do
      expect(described_class::MAINTENANCE_QUEUES).to contain_exactly('scheduler', 'pull')
    end
  end
end
