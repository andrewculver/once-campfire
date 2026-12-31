class Users::Webhooks::DeliveriesController < ApplicationController
  include WebhookScoped

  def show
    @delivery = @endpoint.deliveries.includes(:event).find(params[:id])
    @attempts = @delivery.delivery_attempts.order(:id)
  end
end
