# Each person's webhooks are their own: the endpoints and the events sent to them belong to a user.
BulletTrain::OutgoingWebhooks.parent_class = "User"

Rails.application.config.outgoing_webhooks.tap do |config|
  # Requests carry their signature in X-Webhook-Campfire-Signature, with -Timestamp and -Id beside it.
  config[:webhook_headers_namespace] = "X-Webhook-Campfire"

  # Anyone can add a webhook, so they only ever go to public addresses. The networks a deployment refuses for link
  # previews and push notifications are refused here too.
  config[:blocked_cidrs] += ENV.fetch("SURFGUARD_DENIED_NETWORKS", "").split

  # Secrets are stored as they are, like bot keys: Campfire has no Active Record encryption keys.
  config[:encrypt_webhook_secrets] = false
end
