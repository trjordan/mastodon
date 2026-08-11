# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::Metrics::Measure::QueueDepthMeasure do
  subject { described_class.new(start_at, end_at, params) }

  let(:start_at) { 2.days.ago }
  let(:end_at)   { Time.now.utc }

  let(:params) { ActionController::Parameters.new(queue_name: 'default') }

  before do
    Fabricate(:queue_health_sample, queue_name: 'default', depth: 10, sampled_at: 1.day.ago)
    Fabricate(:queue_health_sample, queue_name: 'default', depth: 250, sampled_at: 1.day.ago + 1.hour)
    Fabricate(:queue_health_sample, queue_name: 'default', depth: 3, sampled_at: 1.hour.ago)
    Fabricate(:queue_health_sample, queue_name: 'push', depth: 4_000, sampled_at: 1.hour.ago)
  end

  describe '#key' do
    it 'returns the expected key' do
      expect(subject.key).to eq 'queue_depth'
    end
  end

  describe '#unit' do
    it 'is reported in jobs' do
      expect(subject.unit).to eq 'jobs'
    end
  end

  describe '#total' do
    it 'returns the peak depth for the requested queue' do
      expect(subject.total).to eq 250
    end

    it 'ignores other queues' do
      expect(subject.total).to_not eq 4_000
    end

    context 'with a queue that has no samples' do
      let(:params) { ActionController::Parameters.new(queue_name: 'fasp') }

      it 'returns zero' do
        expect(subject.total).to eq 0
      end
    end
  end

  describe '#previous_total' do
    before do
      Fabricate(:queue_health_sample, queue_name: 'default', depth: 900, sampled_at: 3.days.ago)
    end

    it 'returns the peak depth from the preceding window' do
      expect(subject.previous_total).to eq 900
    end
  end

  describe '#data' do
    it 'returns one point per day in the period' do
      expect(subject.data.size).to eq 3
    end

    it 'returns the daily peak for days with samples' do
      expect(subject.data.map { |point| point[:value] }).to include('250')
    end
  end
end
