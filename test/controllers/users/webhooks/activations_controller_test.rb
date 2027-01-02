require "test_helper"

class Users::Webhooks::ActivationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :kevin
    @endpoint = create_webhook_endpoint(:kevin)
  end

  test "destroy turns the webhook off, so nothing is sent to it" do
    stub_webhook_receiver

    delete user_webhook_activation_url(@endpoint)
    assert_redirected_to user_webhook_url(@endpoint)
    assert @endpoint.reload.deactivated?

    perform_enqueued_webhook_jobs do
      rooms(:designers).messages.create!(creator: users(:jason), body: "Hello")
    end
    assert_not_requested :post, WEBHOOK_TEST_URL

    get user_webhook_url(@endpoint)
    assert_select "form[action=?] input[type=checkbox]:not([checked])", user_webhook_activation_path(@endpoint)
    assert_select "li", text: /Not sent/
  end

  test "create turns it back on, and forgets the failures that turned it off" do
    @endpoint.update!(deactivated_at: 1.day.ago, deactivation_limit_reached_at: 4.days.ago, consecutive_failed_deliveries: 60)

    post user_webhook_activation_url(@endpoint)

    assert_redirected_to user_webhook_url(@endpoint)
    assert @endpoint.reload.active?
    assert_equal [ nil, 0 ], @endpoint.values_at(:deactivation_limit_reached_at, :consecutive_failed_deliveries)
  end

  test "someone else's webhook can't be turned off" do
    endpoint = create_webhook_endpoint(:david)

    assert_raises(ActiveRecord::RecordNotFound) { delete user_webhook_activation_url(endpoint) }
    assert endpoint.reload.active?
  end
end
