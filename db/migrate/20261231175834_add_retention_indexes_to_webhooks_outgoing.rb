# This migration comes from bullet_train-outgoing_webhooks (originally 20261119000003)
# Indexes used by delivery history retention.
# - deliveries.created_at and events.created_at: find rows older than the retention period.
# - deliveries.event_id: keep events that still have deliveries (the existing index starts with endpoint_id).
# - deliveries.duplicate_of_id (partial, only marked duplicates): keep deliveries that duplicates point at.
#
# The gem's version builds them concurrently and checks for invalid indexes through PostgreSQL. Campfire runs on
# SQLite, so they're just added. The gem's index on delivery_attempts.delivery_id is left out: an earlier migration
# already added one.
class AddRetentionIndexesToWebhooksOutgoing < ActiveRecord::Migration[7.0]
  def change
    add_index :webhooks_outgoing_deliveries, :created_at
    add_index :webhooks_outgoing_deliveries, :event_id
    add_index :webhooks_outgoing_deliveries, :duplicate_of_id, where: "duplicate_of_id IS NOT NULL"
    add_index :webhooks_outgoing_events, :created_at
  end
end
