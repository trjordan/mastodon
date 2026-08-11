# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Scheduler::QueueHealthScheduler do
  subject { described_class.new }

  let(:default_queue) { instance_double(Sidekiq::Queue, name: 'default', size: 12, latency: 3.5) }
  let(:ingress_queue) { instance_double(Sidekiq::Queue, name: 'ingress', size: 0, latency: 0.0) }

  before do
    allow(Sidekiq::Queue).to receive(:all).and_return([default_queue, ingress_queue])
    allow(Sidekiq::ScheduledSet).to receive(:new).and_return([])
    allow(Sidekiq::RetrySet).to receive(:new).and_return([])
    allow(Sidekiq::WorkSet).to receive(:new).and_return([])
  end

  describe '#perform' do
    it 'records one sample per queue' do
      expect { subject.perform }.to change(QueueHealthSample, :count).by(2)
    end

    it 'records the depth reported by Sidekiq' do
      subject.perform

      expect(QueueHealthSample.for_queue('default').first.depth).to eq 12
    end

    it 'records the latency reported by Sidekiq' do
      subject.perform

      expect(QueueHealthSample.for_queue('default').first.latency).to eq 3.5
    end

    it 'stamps every sample in a run with the same timestamp' do
      subject.perform

      expect(QueueHealthSample.distinct.count(:sampled_at)).to eq 1
    end

    context 'when no queues exist' do
      before do
        allow(Sidekiq::Queue).to receive(:all).and_return([])
      end

      it 'records nothing' do
        expect { subject.perform }.to_not change(QueueHealthSample, :count)
      end
    end

    context 'with jobs in the scheduled set' do
      before do
        allow(Sidekiq::ScheduledSet).to receive(:new).and_return([
          instance_double(Sidekiq::SortedEntry, queue: 'default'),
          instance_double(Sidekiq::SortedEntry, queue: 'default'),
          instance_double(Sidekiq::SortedEntry, queue: 'ingress'),
        ])
      end

      it 'attributes the scheduled backlog to the right queue' do
        subject.perform

        expect(QueueHealthSample.for_queue('default').first.scheduled_backlog).to eq 2
      end

      it 'attributes the remainder to the other queue' do
        subject.perform

        expect(QueueHealthSample.for_queue('ingress').first.scheduled_backlog).to eq 1
      end
    end

    context 'with jobs in the retry set' do
      before do
        allow(Sidekiq::RetrySet).to receive(:new).and_return([
          instance_double(Sidekiq::SortedEntry, queue: 'default'),
        ])
      end

      it 'records the retry backlog' do
        subject.perform

        expect(QueueHealthSample.for_queue('default').first.retry_backlog).to eq 1
      end
    end

    context 'when reading a Sidekiq set fails' do
      before do
        allow(Sidekiq::ScheduledSet).to receive(:new).and_raise(Redis::CannotConnectError)
      end

      it 'still records samples' do
        expect { subject.perform }.to change(QueueHealthSample, :count).by(2)
      end

      it 'reports a zero backlog rather than failing' do
        subject.perform

        expect(QueueHealthSample.for_queue('default').first.scheduled_backlog).to eq 0
      end
    end

    context 'with pickup latency observations recorded by the middleware' do
      before do
        key = Mastodon::QueueLatencyMiddleware.observations_key('default')

        RedisConnection.with do |redis|
          redis.del(key)
          redis.rpush(key, (1..100).map(&:to_f))
        end
      end

      it 'records the p95 of the observations' do
        subject.perform

        expect(QueueHealthSample.for_queue('default').first.pickup_latency_p95).to eq 96.0
      end

      it 'drains the key so the next interval starts clean' do
        subject.perform

        remaining = RedisConnection.with { |redis| redis.llen(Mastodon::QueueLatencyMiddleware.observations_key('default')) }

        expect(remaining).to eq 0
      end

      it 'records zero for a queue with no observations' do
        subject.perform

        expect(QueueHealthSample.for_queue('ingress').first.pickup_latency_p95).to eq 0.0
      end
    end

    context 'with samples outside the retention period' do
      before do
        Fabricate(:queue_health_sample, sampled_at: (QueueHealthSample::RETENTION_PERIOD + 1.day).ago)
      end

      it 'prunes them' do
        subject.perform

        expect(QueueHealthSample.where(sampled_at: ...QueueHealthSample::RETENTION_PERIOD.ago)).to be_empty
      end
    end
  end
end
