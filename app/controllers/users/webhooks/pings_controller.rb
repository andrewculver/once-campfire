class Users::Webhooks::PingsController < ApplicationController
  include WebhookScoped

  # A ping is an event with nothing in it, sent to this webhook alone, to see that it gets there.
  def create
    if @endpoint.ping
      redirect_to user_webhook_url(@endpoint), notice: "✓"
    else
      redirect_to user_webhook_url(@endpoint), alert: "Turn the webhook on to ping it."
    end
  end
end
