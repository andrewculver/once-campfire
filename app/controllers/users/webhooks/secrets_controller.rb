class Users::Webhooks::SecretsController < ApplicationController
  include WebhookScoped

  # The secret it replaces keeps signing deliveries for a day, so the receiver can be switched over without missing any.
  def update
    @endpoint.rotate_webhook_secret!(rotated_by: Current.user)
    redirect_to user_webhook_url(@endpoint), flash: { revealed_webhook_secret: @endpoint.id }
  end
end
