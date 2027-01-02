class Users::Webhooks::ReplaysController < ApplicationController
  include WebhookScoped

  before_action :ensure_endpoint_active, :set_time_zone

  def new
    @range = Webhooks::Outgoing::RedeliveryRange.new(time_zone: @time_zone)
  end

  # Finding what was sent between the two times is left to a job, which sends each of them again.
  def create
    @range = Webhooks::Outgoing::RedeliveryRange.new(time_zone: @time_zone, **range_params)

    if @range.valid?
      @endpoint.redeliver_events(from: @range.from, to: @range.to, include_delivered: @range.include_delivered)
      redirect_to user_webhook_url(@endpoint), notice: "✓"
    else
      render :new, status: :unprocessable_content
    end
  end

  private
    def ensure_endpoint_active
      redirect_to user_webhook_url(@endpoint), alert: "Turn the webhook on to send to it again." if @endpoint.deactivated?
    end

    # The two times are typed as the person's own clock shows them.
    def set_time_zone
      @time_zone = Current.user.time_zone || Time.zone
    end

    def range_params
      params.fetch(:replay, {}).permit(:from, :to, :include_delivered).to_h.symbolize_keys
    end
end
