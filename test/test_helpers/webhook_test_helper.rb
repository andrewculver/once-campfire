module WebhookTestHelper
  WEBHOOK_TEST_URL = "https://hooks.example.com/campfire"
  WEBHOOK_PUBLIC_TEST_IP = "93.184.216.34"
  WEBHOOK_EVENT_TYPE_IDS = %w[ message.created message.updated message.deleted boost.created boost.deleted ]

  private
    # An endpoint's address is resolved when it's saved, and again before each delivery. A new endpoint is pinged,
    # which most tests have no use for, so these aren't unless they ask to be.
    def create_webhook_endpoint(user, ping: false, **attributes)
      stub_system_dns_resolution(WEBHOOK_PUBLIC_TEST_IP)

      user = users(user) unless user.is_a?(User)
      with_webhook_setting :automatic_pings_enabled, ping do
        user.webhooks_outgoing_endpoints.create!(name: "Notifier", url: WEBHOOK_TEST_URL, **attributes)
      end
    end

    def stub_webhook_receiver(**response)
      stub_request(:post, WEBHOOK_TEST_URL).to_return({ status: 200 }.merge(response))
    end

    def perform_enqueued_webhook_jobs(&)
      perform_enqueued_jobs only: [ Webhooks::Outgoing::GenerateJob, Webhooks::Outgoing::DeliveryJob, Webhooks::Outgoing::BulkRedeliveryJob ], &
    end

    def webhook_events_for(user)
      users(user).webhooks_outgoing_events.order(:id)
    end

    def with_webhook_setting(setting, value)
      original, Rails.configuration.outgoing_webhooks[setting] = Rails.configuration.outgoing_webhooks[setting], value
      yield
    ensure
      Rails.configuration.outgoing_webhooks[setting] = original
    end
end
