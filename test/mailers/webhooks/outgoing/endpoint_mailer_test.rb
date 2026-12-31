require "test_helper"

class Webhooks::Outgoing::EndpointMailerTest < ActionMailer::TestCase
  setup do
    @endpoint = create_webhook_endpoint(:david)
    @endpoint_url = "http://www.example.com/users/me/webhooks/#{@endpoint.id}"
  end

  test "an endpoint that keeps failing is marked, and its owner is told where to look" do
    with_webhook_setting :automatic_endpoint_deactivation_settings, { max_limit: 1, deactivation_in: 3.days } do
      assert_emails 1 do
        perform_enqueued_jobs only: ActionMailer::MailDeliveryJob do
          @endpoint.handle_exhausted_delivery_attempts
        end
      end
    end

    assert @endpoint.reload.marked_for_deactivation?

    email = ActionMailer::Base.deliveries.last
    assert_equal [ "david@37signals.com" ], email.to
    assert_equal "Deliveries to your webhook Notifier keep failing", email.subject
    assert_includes email.html_part.body.to_s, %(href="#{@endpoint_url}")
    assert_includes email.text_part.body.to_s, @endpoint_url
    assert_includes email.text_part.body.to_s, WEBHOOK_TEST_URL
  end

  test "deactivated" do
    email = Webhooks::Outgoing::EndpointMailer.deactivated(@endpoint)

    assert_equal [ "david@37signals.com" ], email.to
    assert_equal "Your webhook Notifier has been turned off", email.subject
    assert_includes email.html_part.body.to_s, %(href="#{@endpoint_url}")
    assert_includes email.text_part.body.to_s, "Once it's fixed, you can turn it back on."
  end

  test "nothing is sent for someone without an email address" do
    users(:david).update_columns email_address: nil

    assert_no_emails do
      Webhooks::Outgoing::EndpointMailer.deactivated(@endpoint).deliver_now
    end
  end
end
