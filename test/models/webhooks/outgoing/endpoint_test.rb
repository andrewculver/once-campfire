require "test_helper"

class Webhooks::Outgoing::EndpointTest < ActiveSupport::TestCase
  test "an endpoint that lists no event types listens for them all" do
    everything = create_webhook_endpoint(:david)
    messages = create_webhook_endpoint(:david, event_type_ids: [ "message.created", "message.deleted" ])
    boosts = create_webhook_endpoint(:jason, event_type_ids: [ "boost.created" ])

    assert_equal [ everything, messages ], Webhooks::Outgoing::Endpoint.listening_for_event_type_id("message.created").order(:id)
    assert_equal [ everything ], Webhooks::Outgoing::Endpoint.listening_for_event_type_id("message.updated").order(:id)
    assert_equal [ everything, boosts ], Webhooks::Outgoing::Endpoint.listening_for_event_type_id("boost.created").order(:id)
    assert_equal [ boosts ], users(:jason).webhooks_outgoing_endpoints.listening_for_event_type_id("boost.created")

    assert everything.listening_for_all_event_types?
    assert_not messages.listening_for_all_event_types?
  end

  test "an event type is matched whole, and as a value" do
    create_webhook_endpoint(:david, event_type_ids: [ "message.created" ])

    assert_empty Webhooks::Outgoing::Endpoint.listening_for_event_type_id("message")
    assert_empty Webhooks::Outgoing::Endpoint.listening_for_event_type_id("message.created' or 1=1 --")
  end

  test "an endpoint can't list an event type that doesn't exist" do
    stub_system_dns_resolution(WEBHOOK_PUBLIC_TEST_IP)
    endpoint = users(:david).webhooks_outgoing_endpoints.build(name: "Notifier", url: WEBHOOK_TEST_URL, event_type_ids: [ "room.created" ])

    assert_not endpoint.valid?
    assert endpoint.errors.of_kind?(:event_type_ids, :unknown_event_types)
  end

  test "an endpoint gets a secret, which isn't part of its JSON" do
    endpoint = create_webhook_endpoint(:david)

    assert_equal 64, endpoint.webhook_secret.length
    assert_equal endpoint.webhook_secret.last(4), endpoint.webhook_secret_last4
    assert_not_includes endpoint.to_json, endpoint.webhook_secret
  end

  test "an endpoint has to be on https, on the usual port and at a public address" do
    stub_system_dns_resolution(WEBHOOK_PUBLIC_TEST_IP)

    with_webhook_setting :allowed_schemes, %w[ https ] do # As in production
      assert_not endpoint_at("http://hooks.example.com/campfire").valid?
    end
    assert_not endpoint_at("https://hooks.example.com:8443/campfire").valid?
    assert_not endpoint_at("https://localhost/campfire").valid?
    assert endpoint_at(WEBHOOK_TEST_URL).valid?

    [ "127.0.0.1", "10.0.0.5", "192.168.1.10", "169.254.169.254", "::1", "fd00::1" ].each do |private_ip|
      stub_system_dns_resolution(private_ip)
      endpoint = endpoint_at(WEBHOOK_TEST_URL)

      assert_not endpoint.valid?, "#{private_ip} should be refused"
      assert_equal [ "URL has to be an https address on the public internet" ], endpoint.errors.full_messages
    end
  end

  test "an endpoint can't be on a network the deployment denies" do
    stub_system_dns_resolution(WEBHOOK_PUBLIC_TEST_IP)
    assert endpoint_at(WEBHOOK_TEST_URL).valid?

    with_webhook_setting :blocked_cidrs, Rails.configuration.outgoing_webhooks[:blocked_cidrs] + [ "93.184.216.0/24" ] do
      assert_not endpoint_at(WEBHOOK_TEST_URL).valid?
    end
  end

  test "an endpoint whose address has become private isn't delivered to" do
    stub_webhook_receiver
    endpoint = create_webhook_endpoint(:david)
    stub_system_dns_resolution("10.0.0.5")

    perform_enqueued_webhook_jobs do
      rooms(:watercooler).messages.create!(creator: users(:jason), body: "Hello")
    end

    assert_equal [ "URI is not allowed: #{WEBHOOK_TEST_URL}" ], endpoint.deliveries.sole.delivery_attempts.pluck(:error_message).uniq
    assert_not_requested :post, WEBHOOK_TEST_URL
  end

  test "a delivery is signed with the endpoint's secret" do
    stub_webhook_receiver
    endpoint = create_webhook_endpoint(:david)

    perform_enqueued_webhook_jobs do
      rooms(:watercooler).messages.create!(creator: users(:jason), body: "Hello")
    end

    event = webhook_events_for(:david).sole

    assert_requested(:post, WEBHOOK_TEST_URL) do |request|
      id, timestamp, signature = request.headers.values_at("X-Webhook-Campfire-Id", "X-Webhook-Campfire-Timestamp", "X-Webhook-Campfire-Signature")

      assert_equal event.uuid, id
      assert_equal event.payload, JSON.parse(request.body)
      assert_equal "v2=#{OpenSSL::HMAC.hexdigest("SHA256", endpoint.webhook_secret, "#{id}.#{timestamp}.#{request.body}")}", signature
    end
  end

  test "a delivery is signed as Standard Webhooks are, too" do
    stub_webhook_receiver
    endpoint = create_webhook_endpoint(:david)

    perform_enqueued_webhook_jobs do
      rooms(:watercooler).messages.create!(creator: users(:jason), body: "Hello")
    end

    assert_requested(:post, WEBHOOK_TEST_URL) do |request|
      id, timestamp, signature = request.headers.values_at("Webhook-Id", "Webhook-Timestamp", "Webhook-Signature")
      key = Base64.decode64(endpoint.webhook_secret) # As its libraries read a secret

      assert_equal webhook_events_for(:david).sole.uuid, id
      assert_in_delta Time.current.to_i, timestamp.to_i, 5
      assert_equal "v1,#{Base64.strict_encode64(OpenSSL::HMAC.digest("SHA256", key, "#{id}.#{timestamp}.#{request.body}"))}", signature
    end
  end

  test "while the secret before this one still signs, both sign" do
    stub_webhook_receiver
    endpoint = create_webhook_endpoint(:david)
    endpoint.rotate_webhook_secret!(rotated_by: users(:david))

    perform_enqueued_webhook_jobs do
      rooms(:watercooler).messages.create!(creator: users(:jason), body: "Hello")
    end

    assert_requested(:post, WEBHOOK_TEST_URL) do |request|
      assert_equal 2, request.headers["Webhook-Signature"].split(" ").size
      assert_equal 2, request.headers["X-Webhook-Campfire-Signature"].split(",").size
    end
  end

  test "a new endpoint is pinged, whatever it listens for, and nobody else's is" do
    stub_webhook_receiver
    create_webhook_endpoint(:jason)

    endpoint = perform_enqueued_webhook_jobs do
      create_webhook_endpoint(:david, ping: true, event_type_ids: [ "boost.created" ])
    end

    assert_requested :post, WEBHOOK_TEST_URL, times: 1
    assert_equal [ "ping" ], endpoint.events.map(&:event_type_id)
    assert_equal({ "event_id" => endpoint.events.sole.uuid, "event_type" => "ping", "subject_id" => endpoint.id,
      "subject_type" => "Webhooks::Outgoing::Endpoint", "data" => {} }, endpoint.events.sole.payload)
    assert endpoint.deliveries.sole.delivered?
    assert_empty webhook_events_for(:jason)
  end

  test "an endpoint is pinged again when it's changed or turned back on, and not when it's turned off" do
    stub_webhook_receiver
    endpoint = create_webhook_endpoint(:david)

    assert_difference -> { endpoint.events.count }, +1 do
      endpoint.update!(name: "Renamed")
    end

    assert_no_difference -> { endpoint.events.count } do
      endpoint.deactivate!
    end

    assert_difference -> { endpoint.events.count }, +1 do
      endpoint.reactivate!
    end
  end

  test "a receiver can ask for longer before it's tried again" do
    stub_webhook_receiver status: 503, headers: { "Retry-After" => "3600" }
    endpoint = create_webhook_endpoint(:david)

    perform_enqueued_jobs only: Webhooks::Outgoing::GenerateJob do
      rooms(:watercooler).messages.create!(creator: users(:jason), body: "Hello")
    end

    freeze_time do
      perform_enqueued_jobs only: Webhooks::Outgoing::DeliveryJob

      assert_enqueued_with job: Webhooks::Outgoing::DeliveryJob, args: [ endpoint.deliveries.sole ], queue: "webhooks", at: 1.hour.from_now
    end
  end

  test "a delivery that fails is tried again later, on the webhooks queue" do
    stub_webhook_receiver status: 500
    endpoint = create_webhook_endpoint(:david)

    perform_enqueued_jobs only: Webhooks::Outgoing::GenerateJob do
      rooms(:watercooler).messages.create!(creator: users(:jason), body: "Hello")
    end

    freeze_time do
      perform_enqueued_jobs only: Webhooks::Outgoing::DeliveryJob

      delivery = endpoint.deliveries.sole
      assert_equal [ 500 ], delivery.delivery_attempts.pluck(:response_code)
      assert_not delivery.delivered?
      assert_enqueued_with job: Webhooks::Outgoing::DeliveryJob, args: [ delivery ], queue: "webhooks", at: 5.seconds.from_now
    end
  end

  private
    def endpoint_at(url)
      users(:david).webhooks_outgoing_endpoints.build(name: "Notifier", url: url)
    end
end
