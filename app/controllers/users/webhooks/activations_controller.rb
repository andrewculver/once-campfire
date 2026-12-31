class Users::Webhooks::ActivationsController < ApplicationController
  include WebhookScoped

  def create
    @endpoint.reactivate!
    redirect_to user_webhook_url(@endpoint), notice: "✓"
  end

  def destroy
    @endpoint.deactivate!
    redirect_to user_webhook_url(@endpoint), notice: "✓"
  end
end
