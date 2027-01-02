require "test_helper"

class Webhooks::Outgoing::DeliveryHistoryTest < ActiveSupport::TestCase
  setup do
    stub_webhook_receiver
    @endpoint = create_webhook_endpoint(:david)
  end

  test "what was delivered is deleted after a week, and what wasn't after a month" do
    delivered = deliver_a_message

    stub_webhook_receiver status: 500
    failed = deliver_a_message

    travel_to 8.days.from_now do
      Webhooks::Outgoing::DeliveryHistoryCleanupJob.perform_now

      assert_not Webhooks::Outgoing::Delivery.exists?(delivered.id)
      assert_not Webhooks::Outgoing::Event.exists?(delivered.event_id)
      assert_empty Webhooks::Outgoing::DeliveryAttempt.where(delivery_id: delivered.id)

      assert Webhooks::Outgoing::Delivery.exists?(failed.id)
      assert_equal 10, failed.delivery_attempts.count
    end

    travel_to 31.days.from_now do
      Webhooks::Outgoing::DeliveryHistoryCleanupJob.perform_now

      assert_empty Webhooks::Outgoing::Delivery.all
      assert_empty Webhooks::Outgoing::DeliveryAttempt.all
      assert_empty Webhooks::Outgoing::Event.all
    end
  end

  test "an event is kept while one of its deliveries is" do
    create_webhook_endpoint(:david, name: "Another of David's")
    stub_request(:post, WEBHOOK_TEST_URL).to_return({ status: 200 }, { status: 500 })
    deliver_a_message
    event = webhook_events_for(:david).sole

    travel_to 8.days.from_now do
      Webhooks::Outgoing::DeliveryHistoryCleanupJob.perform_now

      assert_equal 1, event.deliveries.count
      assert Webhooks::Outgoing::Event.exists?(event.id)
    end
  end

  private
    def deliver_a_message
      perform_enqueued_webhook_jobs do
        rooms(:watercooler).messages.create!(creator: users(:jason), body: "Hello")
      end

      @endpoint.deliveries.order(:id).last
    end
end
