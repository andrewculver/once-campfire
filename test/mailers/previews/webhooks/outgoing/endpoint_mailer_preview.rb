class Webhooks::Outgoing::EndpointMailerPreview < ActionMailer::Preview
  def deactivation_limit_reached
    Webhooks::Outgoing::EndpointMailer.deactivation_limit_reached(endpoint)
  end

  def deactivated
    Webhooks::Outgoing::EndpointMailer.deactivated(endpoint)
  end

  private
    def endpoint
      Webhooks::Outgoing::Endpoint.first ||
        User.without_bots.first.webhooks_outgoing_endpoints.new(id: 1, name: "Notifier", url: "https://hooks.example.com/campfire")
    end
end
