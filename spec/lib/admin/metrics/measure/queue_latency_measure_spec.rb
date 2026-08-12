# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::Metrics::Measure::QueueLatencyMeasure do
  subject { described_class.new(start_at, end_at, params) }

  let(:start_at) { 2.days.ago }
  let(:end_at)   { Time.now.utc }

  let(:params) { ActionController::Parameters.new(queue_name: 'default') }

  before do
    Fabricate(:queue_health_sample, queue_name: 'default', latency: 4.0, sampled_at: 1.day.ago)
    Fabricate(:queue_health_sample, queue_name: 'default', latency: 42.0, sampled_at: 1.day.ago + 1.hour)
    Fabricate(:queue_health_sample, queue_name: 'default', latency: 7.0, sampled_at: 1.hour.ago)
    Fabricate(:queue_health_sample, queue_name: 'ingress', latency: 900.0, sampled_at: 1.hour.ago)
  end

  describe '#key' do
    it 'returns the expected key' do
      expect(subject.key).to eq 'queue_latency'
    end
  end

  describe '#unit' do
    it 'is reported in seconds' do
      expect(subject.unit).to eq 'seconds'
    end
  end

  describe '#total' do
    it 'returns the peak latency for the requested queue' do
      expect(subject.total).to eq 42.0
    end

    it 'ignores other queues' do
      expect(subject.total).to_not eq 900.0
    end

    context 'with a queue that has no samples' do
      let(:params) { ActionController::Parameters.new(queue_name: 'mailers') }

      it 'returns zero' do
        expect(subject.total).to eq 0.0
      end
    end

    context 'without an explicit queue name' do
      let(:params) { ActionController::Parameters.new({}) }

      it 'falls back to the default queue' do
        expect(subject.total).to eq 42.0
      end
    end
  end

  describe '#data' do
    it 'returns one point per day in the period' do
      expect(subject.data.size).to eq 3
    end

    it 'returns the daily peak for days with samples' do
      expect(subject.data.map { |point| point[:value] }).to include('42.0')
    end

    it 'returns zero for days without samples' do
      expect(subject.data.first[:value]).to eq '0.0'
    end
  end
end
