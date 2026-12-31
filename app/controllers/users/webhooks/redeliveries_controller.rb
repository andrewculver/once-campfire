class Users::Webhooks::RedeliveriesController < ApplicationController
  include WebhookScoped

  REFUSALS = {
    delivered: "It's been delivered already.",
    endpoint_deactivated: "Turn the webhook on to send it again.",
    in_progress: "It's being sent right now.",
    changed: "It's been tried again since this page loaded."
  }

  # The page says how many attempts it showed, so that a second click, or an old page, doesn't send it twice.
  def create
    delivery = @endpoint.deliveries.find(params[:delivery_id])
    result = delivery.redeliver(expected_attempt_count: Integer(params[:attempt_count].to_s, 10, exception: false))

    if result == :queued
      redirect_to user_webhook_delivery_url(@endpoint, delivery), notice: "✓"
    else
      redirect_to user_webhook_delivery_url(@endpoint, delivery), alert: REFUSALS.fetch(result, "It couldn't be sent again.")
    end
  end
end
