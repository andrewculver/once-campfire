module WebhookScoped
  extend ActiveSupport::Concern

  included do
    before_action :set_endpoint
  end

  private
    def set_endpoint
      @endpoint = Current.user.webhooks_outgoing_endpoints.find(params[:webhook_id])
    end
end
