class Users::Webhooks::PreviousSecretsController < ApplicationController
  include WebhookScoped

  def destroy
    @endpoint.revoke_previous_webhook_secret!(rotated_by: Current.user)
    redirect_to user_webhook_url(@endpoint), notice: "✓"
  end
end
