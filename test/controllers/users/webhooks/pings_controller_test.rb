require "test_helper"

class Users::Webhooks::PingsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :kevin
    @endpoint = create_webhook_endpoint(:kevin, event_type_ids: [ "boost.created" ])
  end

  test "create sends a ping to the webhook, whatever it listens for" do
    stub_webhook_receiver

    perform_enqueued_webhook_jobs do
      post user_webhook_ping_url(@endpoint)
    end

    assert_redirected_to user_webhook_url(@endpoint)
    assert_nil flash[:alert]
    assert_requested :post, WEBHOOK_TEST_URL, body: hash_including("event_type" => "ping"), times: 1

    follow_redirect!
    assert_select "a[href=?]", user_webhook_delivery_path(@endpoint, @endpoint.deliveries.sole), text: /Ping/
    assert_select "li", text: /Delivered/
  end

  test "create sends nothing to a webhook that's turned off" do
    @endpoint.deactivate!

    assert_no_difference -> { Webhooks::Outgoing::Event.count } do
      post user_webhook_ping_url(@endpoint)
    end

    assert_redirected_to user_webhook_url(@endpoint)
    assert_equal "Turn the webhook on to ping it.", flash[:alert]

    follow_redirect!
    assert_select "form[action=?]", user_webhook_ping_path(@endpoint), count: 0
  end

  test "someone else's webhook can't be pinged" do
    sign_in :david

    assert_no_difference -> { Webhooks::Outgoing::Event.count } do
      assert_raises(ActiveRecord::RecordNotFound) { post user_webhook_ping_url(@endpoint) }
    end
  end
end
