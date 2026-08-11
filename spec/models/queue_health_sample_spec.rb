# frozen_string_literal: true

require 'rails_helper'

RSpec.describe QueueHealthSample do
  describe 'validations' do
    it 'requires a queue name' do
      sample = Fabricate.build(:queue_health_sample, queue_name: nil)

      expect(sample).to_not be_valid
      expect(sample.errors[:queue_name]).to be_present
    end

    it 'requires a sampled_at timestamp' do
      sample = Fabricate.build(:queue_health_sample, sampled_at: nil)

      expect(sample).to_not be_valid
      expect(sample.errors[:sampled_at]).to be_present
    end

    it 'rejects a negative depth' do
      sample = Fabricate.build(:queue_health_sample, depth: -1)

      expect(sample).to_not be_valid
      expect(sample.errors[:depth]).to be_present
    end

    it 'rejects a negative latency' do
      sample = Fabricate.build(:queue_health_sample, latency: -0.5)

      expect(sample).to_not be_valid
      expect(sample.errors[:latency]).to be_present
    end

    it 'accepts a well formed sample' do
      expect(Fabricate.build(:queue_health_sample)).to be_valid
    end
  end

  describe '#backlogged?' do
    it 'is false below the threshold' do
      sample = Fabricate.build(:queue_health_sample, latency: described_class::BACKLOG_LATENCY_THRESHOLD - 1)

      expect(sample.backlogged?).to be false
    end

    it 'is true at the threshold' do
      sample = Fabricate.build(:queue_health_sample, latency: described_class::BACKLOG_LATENCY_THRESHOLD)

      expect(sample.backlogged?).to be true
    end

    it 'is true above the threshold' do
      sample = Fabricate.build(:queue_health_sample, latency: described_class::BACKLOG_LATENCY_THRESHOLD + 60)

      expect(sample.backlogged?).to be true
    end
  end

  describe '#saturated?' do
    it 'is true when workers are busy and jobs are waiting' do
      sample = Fabricate.build(:queue_health_sample, busy_workers: 5, depth: 10)

      expect(sample.saturated?).to be true
    end

    it 'is false when nothing is waiting' do
      sample = Fabricate.build(:queue_health_sample, busy_workers: 5, depth: 0)

      expect(sample.saturated?).to be false
    end

    it 'is false when no workers are busy' do
      sample = Fabricate.build(:queue_health_sample, busy_workers: 0, depth: 10)

      expect(sample.saturated?).to be false
    end
  end

  describe '.backlogged' do
    before do
      Fabricate(:queue_health_sample, queue_name: 'default', latency: 1.0)
      Fabricate(:queue_health_sample, queue_name: 'ingress', latency: 900.0)
    end

    it 'returns only samples over the threshold' do
      expect(described_class.backlogged.pluck(:queue_name)).to eq(['ingress'])
    end
  end

  describe '.latest_per_queue' do
    before do
      Fabricate(:queue_health_sample, queue_name: 'default', depth: 1, sampled_at: 10.minutes.ago)
      Fabricate(:queue_health_sample, queue_name: 'default', depth: 7, sampled_at: 1.minute.ago)
      Fabricate(:queue_health_sample, queue_name: 'ingress', depth: 3, sampled_at: 5.minutes.ago)
    end

    it 'returns one row per queue' do
      expect(described_class.latest_per_queue.map(&:queue_name)).to eq(%w(default ingress))
    end

    it 'returns the most recent sample for each queue' do
      default = described_class.latest_per_queue.find { |sample| sample.queue_name == 'default' }

      expect(default.depth).to eq 7
    end
  end

  describe '.prune!' do
    before do
      Fabricate(:queue_health_sample, sampled_at: (described_class::RETENTION_PERIOD + 1.day).ago)
      Fabricate(:queue_health_sample, sampled_at: 1.hour.ago)
    end

    it 'deletes samples outside the retention period' do
      expect { described_class.prune! }.to change(described_class, :count).from(2).to(1)
    end

    it 'keeps samples inside the retention period' do
      described_class.prune!

      expect(described_class.first.sampled_at).to be > described_class::RETENTION_PERIOD.ago
    end
  end
end
