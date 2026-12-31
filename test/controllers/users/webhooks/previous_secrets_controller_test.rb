require "test_helper"

class Users::Webhooks::PreviousSecretsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :kevin
    @endpoint = create_webhook_endpoint(:kevin)
    @endpoint.rotate_webhook_secret!
  end

  test "destroy stops signing with the secret before this one" do
    delete user_webhook_previous_secret_url(@endpoint)

    assert_redirected_to user_webhook_url(@endpoint)
    assert_equal [ @endpoint.reload.webhook_secret ], @endpoint.active_signing_secrets

    follow_redirect!
    assert_select "form[action=?]", user_webhook_previous_secret_path(@endpoint), count: 0
  end

  test "someone else's secrets are left alone" do
    endpoint = create_webhook_endpoint(:david)
    endpoint.rotate_webhook_secret!

    assert_raises(ActiveRecord::RecordNotFound) { delete user_webhook_previous_secret_url(endpoint) }
    assert_equal 2, endpoint.reload.active_signing_secrets.size
  end
end
