require "test_helper"

class Users::Webhooks::RedeliveriesControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :kevin
    @endpoint = create_webhook_endpoint(:kevin)

    stub_webhook_receiver status: 500
    perform_enqueued_webhook_jobs do
      rooms(:designers).messages.create!(creator: users(:jason), body: "Hello")
    end
    @delivery = @endpoint.deliveries.sole
  end

  test "create sends the delivery again, once" do
    stub_webhook_receiver

    perform_enqueued_webhook_jobs do
      post user_webhook_delivery_redelivery_url(@endpoint, @delivery), params: { attempt_count: 10 }
      assert_redirected_to user_webhook_delivery_url(@endpoint, @delivery)
      assert_nil flash[:alert]

      post user_webhook_delivery_redelivery_url(@endpoint, @delivery), params: { attempt_count: 10 }
    end

    assert @delivery.reload.delivered?
    assert_equal 11, @delivery.delivery_attempts.count
    assert @delivery.delivery_attempts.order(:id).last.manual?
  end

  test "create sends again what was delivered, too" do
    stub_webhook_receiver
    perform_enqueued_webhook_jobs do
      post user_webhook_delivery_redelivery_url(@endpoint, @delivery), params: { attempt_count: 10 }
    end
    assert @delivery.reload.delivered?

    perform_enqueued_webhook_jobs do
      post user_webhook_delivery_redelivery_url(@endpoint, @delivery), params: { attempt_count: 11 }
    end

    assert_nil flash[:alert]
    assert_equal 12, @delivery.delivery_attempts.count
    assert_requested :post, WEBHOOK_TEST_URL, times: 12
  end

  test "create from a page that's out of date sends nothing" do
    assert_no_enqueued_jobs only: Webhooks::Outgoing::DeliveryJob do
      post user_webhook_delivery_redelivery_url(@endpoint, @delivery), params: { attempt_count: 3 }
    end

    assert_redirected_to user_webhook_delivery_url(@endpoint, @delivery)
    assert_equal "It's been tried again since this page loaded.", flash[:alert]
  end

  test "create sends nothing to a webhook that's turned off" do
    @endpoint.deactivate!

    assert_no_enqueued_jobs only: Webhooks::Outgoing::DeliveryJob do
      post user_webhook_delivery_redelivery_url(@endpoint, @delivery), params: { attempt_count: 10 }
    end

    assert_equal "Turn the webhook on to send it again.", flash[:alert]
  end

  test "someone else's delivery can't be sent again" do
    sign_in :david

    assert_no_enqueued_jobs only: Webhooks::Outgoing::DeliveryJob do
      assert_raises(ActiveRecord::RecordNotFound) do
        post user_webhook_delivery_redelivery_url(@endpoint, @delivery), params: { attempt_count: 10 }
      end
    end
  end
end
