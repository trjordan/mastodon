# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::Metrics::Dimension::QueueBacklogDimension do
  subject { described_class.new(start_at, end_at, limit, nil) }

  let(:start_at) { 2.days.ago }
  let(:end_at)   { Time.now.utc }
  let(:limit)    { 10 }

  before do
    Fabricate(:queue_health_sample, queue_name: 'default', depth: 5, latency: 2.0, sampled_at: 1.minute.ago)
    Fabricate(:queue_health_sample, queue_name: 'ingress', depth: 900, latency: 600.0, sampled_at: 1.minute.ago)
    Fabricate(:queue_health_sample, queue_name: 'push', depth: 40, latency: 10.0, sampled_at: 1.minute.ago)
  end

  describe '#key' do
    it 'returns the expected key' do
      expect(subject.key).to eq 'queue_backlog'
    end
  end

  describe '#data' do
    it 'returns one row per queue' do
      expect(subject.data.size).to eq 3
    end

    it 'orders queues by descending backlog' do
      expect(subject.data.map { |row| row[:key] }).to eq %w(ingress push default)
    end

    it 'reports the depth as the value' do
      expect(subject.data.first[:value]).to eq '900'
    end

    context 'with a limit lower than the number of queues' do
      let(:limit) { 2 }

      it 'returns only the worst offenders' do
        expect(subject.data.map { |row| row[:key] }).to eq %w(ingress push)
      end
    end

    context 'with older samples present' do
      before do
        Fabricate(:queue_health_sample, queue_name: 'default', depth: 100_000, sampled_at: 2.hours.ago)
      end

      it 'uses only the most recent sample per queue' do
        default = subject.data.find { |row| row[:key] == 'default' }

        expect(default[:value]).to eq '5'
      end
    end
  end
end
