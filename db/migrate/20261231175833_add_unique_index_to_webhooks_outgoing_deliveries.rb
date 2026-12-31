# This migration comes from bullet_train-outgoing_webhooks (originally 20261119000002)
# Adds a unique index so each endpoint gets at most one (non-duplicate) delivery per event.
#
# The gem's version builds the index concurrently and first looks for duplicates left by older versions of the
# gem, both through PostgreSQL. Campfire runs on SQLite and never ran those versions, so the index is just added.
class AddUniqueIndexToWebhooksOutgoingDeliveries < ActiveRecord::Migration[7.0]
  def change
    add_index :webhooks_outgoing_deliveries, [ :endpoint_id, :event_id ], unique: true, where: "duplicate_of_id IS NULL",
      name: "index_webhooks_outgoing_deliveries_unique_endpoint_event"
  end
end
