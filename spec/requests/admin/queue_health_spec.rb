# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin Queue Health' do
  describe 'GET /admin/queue_health' do
    context 'when signed in as an admin' do
      before { sign_in Fabricate(:admin_user) }

      it 'returns http success' do
        get admin_queue_health_path

        expect(response).to have_http_status(200)
      end

      context 'with recorded samples' do
        before do
          Fabricate(:queue_health_sample, queue_name: 'default', depth: 5, sampled_at: 1.minute.ago)
          Fabricate(:queue_health_sample, queue_name: 'ingress', depth: 900, latency: 900.0, sampled_at: 1.minute.ago)
        end

        it 'returns http success' do
          get admin_queue_health_path

          expect(response).to have_http_status(200)
        end

        it 'lists each queue' do
          get admin_queue_health_path

          expect(response.body).to include('ingress')
        end
      end

      context 'without recorded samples' do
        it 'still renders' do
          get admin_queue_health_path

          expect(response).to have_http_status(200)
        end
      end
    end

    context 'when signed in as a regular user' do
      before { sign_in Fabricate(:user) }

      it 'is forbidden' do
        get admin_queue_health_path

        expect(response).to have_http_status(403)
      end
    end

    context 'when signed out' do
      it 'redirects to sign in' do
        get admin_queue_health_path

        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end
end
