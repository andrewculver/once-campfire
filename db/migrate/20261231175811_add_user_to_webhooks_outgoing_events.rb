class AddUserToWebhooksOutgoingEvents < ActiveRecord::Migration[5.2]
  def change
    add_reference :webhooks_outgoing_events, :user, foreign_key: true
  end
end
