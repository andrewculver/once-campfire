require "test_helper"

class Users::WebhooksControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :kevin
    stub_system_dns_resolution(WEBHOOK_PUBLIC_TEST_IP)
  end

  test "index shows my webhooks, and nobody else's" do
    create_webhook_endpoint(:kevin, name: "Mine")
    create_webhook_endpoint(:david, name: "Davids")

    get user_webhooks_url

    assert_response :ok
    assert_select "menu li strong", text: "Mine"
    assert_select "menu li strong", text: "Davids", count: 0
  end

  test "the profile links to webhooks" do
    get user_profile_url

    assert_select "a[href=?]", user_webhooks_path, text: "Webhooks"
  end

  test "create shows the secret once" do
    get new_user_webhook_url
    assert_response :ok
    assert_select "input[type=checkbox][name=?][checked]", "webhook[chosen_event_type_ids][]", count: 5

    assert_difference -> { users(:kevin).webhooks_outgoing_endpoints.count }, +1 do
      post user_webhooks_url, params: { webhook: { name: "Notifier", url: WEBHOOK_TEST_URL, chosen_event_type_ids: [ "", "message.created", "boost.created" ] } }
    end

    endpoint = users(:kevin).webhooks_outgoing_endpoints.last
    assert_redirected_to user_webhook_url(endpoint)
    assert_equal [ "message.created", "boost.created" ], endpoint.event_type_ids

    follow_redirect!
    assert_select "input[value=?]", endpoint.webhook_secret
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_select "meta[name=turbo-cache-control][content=no-cache]"

    get user_webhook_url(endpoint)
    assert_select "input[value=?]", endpoint.webhook_secret, count: 0
    assert_select "input[value=?]", "…#{endpoint.webhook_secret.last(4)}"
    assert_select "meta[name=turbo-cache-control]", count: 0
  end

  test "create pings the new webhook" do
    stub_webhook_receiver

    perform_enqueued_webhook_jobs do
      post user_webhooks_url, params: { webhook: { name: "Notifier", url: WEBHOOK_TEST_URL, chosen_event_type_ids: [ "", "boost.created" ] } }
    end

    endpoint = users(:kevin).webhooks_outgoing_endpoints.last
    assert endpoint.deliveries.sole.delivered?
    assert_requested :post, WEBHOOK_TEST_URL, body: hash_including("event_type" => "ping", "data" => {}), times: 1

    follow_redirect!
    assert_select "a[href=?]", user_webhook_delivery_path(endpoint, endpoint.deliveries.sole), text: /Ping/
  end

  test "create with every kind of event on listens for everything, the kinds added later too" do
    post user_webhooks_url, params: { webhook: { name: "Notifier", url: WEBHOOK_TEST_URL, chosen_event_type_ids: [ "" ] + WEBHOOK_EVENT_TYPE_IDS } }

    assert users(:kevin).webhooks_outgoing_endpoints.last.listening_for_all_event_types?
  end

  test "create with no kind of event on is refused" do
    assert_no_difference -> { Webhooks::Outgoing::Endpoint.count } do
      post user_webhooks_url, params: { webhook: { name: "Notifier", url: WEBHOOK_TEST_URL, chosen_event_type_ids: [ "" ] } }
    end

    assert_response :unprocessable_content
    assert_select "[role=alert]", text: "Choose at least one kind of event"
    assert_select "input[type=checkbox][name=?][checked]", "webhook[chosen_event_type_ids][]", count: 0
  end

  test "create with an address that isn't public is refused" do
    stub_system_dns_resolution("192.168.1.10")

    assert_no_difference -> { Webhooks::Outgoing::Endpoint.count } do
      post user_webhooks_url, params: { webhook: { name: "Notifier", url: "https://router.example.com/", chosen_event_type_ids: [ "message.created" ] } }
    end

    assert_response :unprocessable_content
    assert_select "[role=alert]", text: "URL has to be an https address on the public internet"
    assert_select "input[name=?][value=?]", "webhook[url]", "https://router.example.com/"
  end

  test "create ignores who it's for and its secret" do
    post user_webhooks_url, params: { webhook: { name: "Notifier", url: WEBHOOK_TEST_URL, chosen_event_type_ids: [ "message.created" ],
      user_id: users(:david).id, webhook_secret: "chosen", deactivated_at: Time.current } }

    endpoint = Webhooks::Outgoing::Endpoint.last
    assert_equal users(:kevin), endpoint.user
    assert_not_equal "chosen", endpoint.webhook_secret
    assert endpoint.active?
  end

  test "show lists what was sent" do
    stub_webhook_receiver
    endpoint = create_webhook_endpoint(:kevin)
    perform_enqueued_webhook_jobs do
      rooms(:designers).messages.create!(creator: users(:jason), body: "Hello")
    end

    get user_webhook_url(endpoint)

    assert_response :ok
    assert_select "a[href=?]", user_webhook_delivery_path(endpoint, endpoint.deliveries.sole), text: /New messages\s+in Designers/
    assert_select "li", text: /Delivered/
  end

  test "update" do
    endpoint = create_webhook_endpoint(:kevin)

    get edit_user_webhook_url(endpoint)
    assert_response :ok
    assert_select "input[name=?][value=?]", "webhook[name]", "Notifier"

    put user_webhook_url(endpoint), params: { webhook: { name: "Renamed", url: "https://hooks.example.com/elsewhere", chosen_event_type_ids: [ "", "message.deleted" ] } }

    assert_redirected_to user_webhook_url(endpoint)
    assert_equal [ "Renamed", "https://hooks.example.com/elsewhere", [ "message.deleted" ] ], endpoint.reload.values_at(:name, :url, :event_type_ids)
  end

  test "update that can't be saved shows why" do
    endpoint = create_webhook_endpoint(:kevin)

    put user_webhook_url(endpoint), params: { webhook: { name: "", url: WEBHOOK_TEST_URL, chosen_event_type_ids: [ "message.created" ] } }

    assert_response :unprocessable_content
    assert_select "[role=alert]", text: "Name is missing"
    assert_equal "Notifier", endpoint.reload.name
  end

  test "destroy takes the record of what was sent with it" do
    stub_webhook_receiver
    endpoint = create_webhook_endpoint(:kevin)
    perform_enqueued_webhook_jobs do
      rooms(:designers).messages.create!(creator: users(:jason), body: "Hello")
    end

    assert_difference -> { Webhooks::Outgoing::Endpoint.count } => -1, -> { Webhooks::Outgoing::Delivery.count } => -1, -> { Webhooks::Outgoing::DeliveryAttempt.count } => -1 do
      delete user_webhook_url(endpoint)
    end

    assert_redirected_to user_webhooks_url
  end

  test "someone else's webhook can't be seen, changed or deleted" do
    endpoint = create_webhook_endpoint(:david)

    assert_raises(ActiveRecord::RecordNotFound) { get user_webhook_url(endpoint) }
    assert_raises(ActiveRecord::RecordNotFound) { get edit_user_webhook_url(endpoint) }
    assert_raises(ActiveRecord::RecordNotFound) { put user_webhook_url(endpoint), params: { webhook: { name: "Taken" } } }
    assert_raises(ActiveRecord::RecordNotFound) { delete user_webhook_url(endpoint) }

    assert_equal "Notifier", endpoint.reload.name
  end

  test "webhooks need someone signed in, and bots don't get them" do
    delete session_url

    get user_webhooks_url
    assert_redirected_to new_session_url

    get user_webhooks_url, headers: { "Authorization" => "Bearer #{users(:bender).bot_key}" }
    assert_response :forbidden
  end
end
