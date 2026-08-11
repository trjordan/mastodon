# frozen_string_literal: true

Fabricator(:queue_health_sample) do
  queue_name 'default'
  depth 0
  latency 0.0
  scheduled_backlog 0
  retry_backlog 0
  busy_workers 0
  sampled_at { Time.now.utc }
end
