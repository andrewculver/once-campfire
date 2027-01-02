class Users::WebhooksController < ApplicationController
  DELIVERIES_SHOWN = 50

  before_action :set_endpoint, only: %i[ show edit update destroy ]

  def index
    @endpoints = Current.user.webhooks_outgoing_endpoints.ordered
  end

  def new
    @endpoint = Current.user.webhooks_outgoing_endpoints.new
  end

  def create
    @endpoint = Current.user.webhooks_outgoing_endpoints.new(endpoint_params)

    if @endpoint.save
      redirect_to user_webhook_url(@endpoint), flash: { revealed_webhook_secret: @endpoint.id }
    else
      render :new, status: :unprocessable_content
    end
  end

  # A secret is shown once, right after it's made. That page is kept out of the browser's cache.
  def show
    @secret_revealed = flash[:revealed_webhook_secret] == @endpoint.id
    response.headers["Cache-Control"] = "no-store" if @secret_revealed

    @deliveries = @endpoint.deliveries.with_attempt_count.includes(:event, :endpoint).order(id: :desc).limit(DELIVERIES_SHOWN)
  end

  def edit
  end

  def update
    if @endpoint.update(endpoint_params)
      redirect_to user_webhook_url(@endpoint), notice: "✓"
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @endpoint.destroy
    redirect_to user_webhooks_url
  end

  private
    def set_endpoint
      @endpoint = Current.user.webhooks_outgoing_endpoints.find(params[:id])
    end

    def endpoint_params
      params.require(:webhook).permit(:name, :url, chosen_event_type_ids: [])
    end
end
