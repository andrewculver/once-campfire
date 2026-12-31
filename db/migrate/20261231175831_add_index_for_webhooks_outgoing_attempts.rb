class AddIndexForWebhooksOutgoingAttempts < ActiveRecord::Migration[8.0]
  def change
    add_index :webhooks_outgoing_delivery_attempts, :delivery_id
  end
end
