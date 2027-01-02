# This migration comes from bullet_train-outgoing_webhooks (originally 20270101000001)
class AddRetryScheduleEndsAtToWebhooksOutgoingDeliveries < ActiveRecord::Migration[7.0]
  def change
    add_column :webhooks_outgoing_deliveries, :retry_schedule_ends_at, :datetime
  end
end
