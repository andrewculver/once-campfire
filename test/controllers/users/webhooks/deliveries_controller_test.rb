require "test_helper"

class Users::Webhooks::DeliveriesControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :kevin
    @endpoint = create_webhook_endpoint(:kevin)
  end

  test "show has what was sent and what came back" do
    stub_webhook_receiver status: 200, body: "Thanks"
    deliver_a_message

    get user_webhook_delivery_url(@endpoint, @endpoint.deliveries.sole)

    assert_response :ok
    assert_select "h1", text: "New messages"
    assert_select "pre", text: "Thanks"
    assert_select "pre", text: /"event_type": "message.created"/
    assert_select "form[action=?]", user_webhook_delivery_redelivery_path(@endpoint, @endpoint.deliveries.sole), count: 0
  end

  test "show offers to send again what wasn't delivered" do
    stub_webhook_receiver status: 503, body: "Down for maintenance"
    deliver_a_message
    delivery = @endpoint.deliveries.sole

    get user_webhook_delivery_url(@endpoint, delivery)

    assert_select "pre", text: "Down for maintenance", count: 7
    assert_select "span.txt-negative", text: "503", count: 7
    assert_select "form[action=?] input[name=attempt_count][value='7']", user_webhook_delivery_redelivery_path(@endpoint, delivery)
  end

  test "a delivery is only shown with the webhook it was sent to, to the person whose webhook it is" do
    stub_webhook_receiver
    davids = create_webhook_endpoint(:david)
    deliver_a_message

    assert_raises(ActiveRecord::RecordNotFound) { get user_webhook_delivery_url(davids, davids.deliveries.sole) }
    assert_raises(ActiveRecord::RecordNotFound) { get user_webhook_delivery_url(@endpoint, davids.deliveries.sole) }
  end

  private
    def deliver_a_message
      perform_enqueued_webhook_jobs do
        rooms(:designers).messages.create!(creator: users(:jason), body: "Hello")
      end
    end
end
