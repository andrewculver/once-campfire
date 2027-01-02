require "application_system_test_case"

class SettingUpWebhooksTest < ApplicationSystemTestCase
  setup do
    stub_system_dns_resolution(WEBHOOK_PUBLIC_TEST_IP)
    sign_in "jz@37signals.com"
  end

  test "adding a webhook shows its secret once" do
    visit user_profile_url
    click_on "Webhooks"
    find("a[aria-label='Add a webhook']").click

    fill_in "Name the webhook", with: "Notifier"
    fill_in "Webhook URL", with: WEBHOOK_TEST_URL
    find("label.switch", text: "Send edited messages").click
    find("label.switch", text: "Send removed boosts").click
    click_on "Save changes"

    assert_selector "h1", text: "Notifier"
    assert_text "New messages, Deleted messages, and New boosts"
    assert_text "Copy the secret now."
    assert_selector "menu li", text: "Ping"

    endpoint = users(:jz).webhooks_outgoing_endpoints.sole
    assert_equal endpoint.webhook_secret, find("input[aria-label='Signing secret'][readonly]").value

    visit user_webhook_url(endpoint)
    assert_no_selector "input[aria-label='Signing secret']"
    assert_equal "…#{endpoint.webhook_secret.last(4)}", find("input[aria-label='End of the signing secret'][disabled]").value

    visit user_webhooks_url
    assert_selector "menu li", text: "Notifier"
  end

  test "a webhook that can't be saved says why, and keeps what was typed" do
    stub_system_dns_resolution("10.0.0.5")
    visit new_user_webhook_url

    fill_in "Name the webhook", with: "Notifier"
    fill_in "Webhook URL", with: "https://intranet.example.com/hook"
    click_on "Save changes"

    assert_selector "[role=alert]", text: "URL has to be an https address on the public internet"
    assert_field "Name the webhook", with: "Notifier"
    assert_not users(:jz).webhooks_outgoing_endpoints.exists?
  end

  test "turning a webhook off and back on" do
    endpoint = create_webhook_endpoint(:jz)
    visit user_webhook_url(endpoint)

    find("label.switch", text: "Send to this webhook").click
    assert_text "Turned off"
    assert endpoint.reload.deactivated?

    find("label.switch", text: "Send to this webhook").click
    assert_no_text "Turned off"
    assert endpoint.reload.active?
  end

  test "making a new secret" do
    endpoint = create_webhook_endpoint(:jz)
    visit user_webhook_url(endpoint)

    accept_confirm do
      find("button[aria-label='Make a new signing secret']").click
    end

    assert_text "Copy the secret now."
    assert_text "The secret before this one also signs until"
    assert_equal endpoint.reload.webhook_secret, find("input[aria-label='Signing secret'][readonly]").value

    accept_confirm do
      find("button[aria-label='Stop signing with the secret before this one']").click
    end

    assert_no_text "The secret before this one also signs until"
    assert_nil endpoint.reload.previous_webhook_secret
  end

  test "pinging a webhook" do
    endpoint = create_webhook_endpoint(:jz)
    visit user_webhook_url(endpoint)
    assert_text "Nothing has been sent yet."

    click_on "Send a ping"

    assert_selector "menu li", text: "Ping"
    assert_equal [ "ping" ], endpoint.events.map(&:event_type_id)
  end

  test "sending again what was sent between two times" do
    endpoint = create_webhook_endpoint(:jz)
    endpoint.ping
    visit user_webhook_url(endpoint)

    click_on "Send again…"
    fill_in "From", with: 2.days.ago
    fill_in "Until", with: 1.day.ago
    find("label.switch", text: "Send what was delivered, too").click

    assert_enqueued_with job: Webhooks::Outgoing::BulkRedeliveryJob, args: ->(args) { args.first == endpoint && args.last[:include_delivered] } do
      accept_confirm do
        find("button[aria-label='Send them again']").click
      end

      assert_selector "h1", text: "Notifier"
    end
  end

  test "renaming and deleting a webhook" do
    endpoint = create_webhook_endpoint(:jz)
    visit user_webhook_url(endpoint)

    click_on "Edit Notifier"
    fill_in "Name the webhook", with: "Renamed"
    click_on "Save changes"
    assert_selector "h1", text: "Renamed"

    click_on "Edit Renamed"
    accept_confirm do
      find("button[aria-label='Delete this webhook']").click
    end

    assert_selector "h1", text: "Webhooks"
    assert_no_text "Renamed"
    assert_not Webhooks::Outgoing::Endpoint.exists?(endpoint.id)
  end
end
