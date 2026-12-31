require "test_helper"

class Users::Webhooks::SecretsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :kevin
    @endpoint = create_webhook_endpoint(:kevin)
  end

  test "update makes a new secret, shown once, and keeps the one before it signing for a day" do
    freeze_time

    assert_changes -> { @endpoint.reload.webhook_secret } do
      put user_webhook_secret_url(@endpoint)
    end

    assert_redirected_to user_webhook_url(@endpoint)
    assert_equal 24.hours.from_now, @endpoint.previous_webhook_secret_expires_at
    assert_equal users(:kevin).id, @endpoint.webhook_secret_rotated_by_id
    assert_equal 2, @endpoint.active_signing_secrets.size

    follow_redirect!
    assert_select "input[value=?]", @endpoint.webhook_secret
    assert_select "form[action=?]", user_webhook_previous_secret_path(@endpoint)

    get user_webhook_url(@endpoint)
    assert_select "input[value=?]", @endpoint.webhook_secret, count: 0
  end

  test "someone else's secret can't be replaced" do
    endpoint = create_webhook_endpoint(:david)

    assert_no_changes -> { endpoint.reload.webhook_secret } do
      assert_raises(ActiveRecord::RecordNotFound) { put user_webhook_secret_url(endpoint) }
    end
  end
end
