# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::SystemCheck::QueueBacklogCheck do
  subject(:check) { described_class.new(user) }

  let(:user) { Fabricate(:user) }

  before do
    Fabricate(:queue_health_sample, queue_name: 'default', latency: 1.0, sampled_at: 1.minute.ago)
  end

  it_behaves_like 'a check available to devops users'

  describe 'skip?' do
    before { allow(user).to receive(:can?).with(:view_devops).and_return(true) }

    context 'when no samples have been recorded' do
      before { QueueHealthSample.delete_all }

      it 'returns true' do
        expect(check.skip?).to be true
      end
    end

    context 'when the newest sample is stale' do
      before do
        QueueHealthSample.delete_all
        Fabricate(:queue_health_sample, sampled_at: (described_class::SAMPLE_FRESHNESS_WINDOW + 5.minutes).ago)
      end

      it 'returns true' do
        expect(check.skip?).to be true
      end
    end
  end

  describe 'pass?' do
    context 'when every queue is keeping up' do
      it 'returns true' do
        expect(check.pass?).to be true
      end
    end

    context 'when a queue is behind' do
      before do
        Fabricate(:queue_health_sample, queue_name: 'ingress', latency: 900.0, sampled_at: 1.minute.ago)
      end

      it 'returns false' do
        expect(check.pass?).to be false
      end
    end

    context 'when a queue was behind but has recovered' do
      before do
        Fabricate(:queue_health_sample, queue_name: 'ingress', latency: 900.0, sampled_at: 10.minutes.ago)
        Fabricate(:queue_health_sample, queue_name: 'ingress', latency: 1.0, sampled_at: 1.minute.ago)
      end

      it 'returns true' do
        expect(check.pass?).to be true
      end
    end
  end

  describe 'message' do
    before do
      Fabricate(:queue_health_sample, queue_name: 'ingress', latency: 900.0, sampled_at: 1.minute.ago)
      Fabricate(:queue_health_sample, queue_name: 'push', latency: 900.0, sampled_at: 1.minute.ago)
    end

    it 'names the backlogged queues' do
      expect(check.message.value).to eq 'ingress, push'
    end

    it 'links to the queue health page' do
      expect(check.message.action).to eq '/admin/queue_health'
    end
  end
end
