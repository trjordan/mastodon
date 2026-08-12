# frozen_string_literal: true

class CreateQueueHealthSamples < ActiveRecord::Migration[8.1]
  def change
    create_table :queue_health_samples do |t|
      t.string :queue_name, null: false
      t.integer :depth, null: false, default: 0
      t.float :latency, null: false, default: 0.0
      t.integer :scheduled_backlog, null: false, default: 0
      t.integer :retry_backlog, null: false, default: 0
      t.integer :busy_workers, null: false, default: 0
      t.float :pickup_latency_p95, null: false, default: 0.0
      t.datetime :sampled_at, null: false

      t.timestamps
    end

    add_index :queue_health_samples, [:queue_name, :sampled_at]
    add_index :queue_health_samples, :sampled_at
  end
end
