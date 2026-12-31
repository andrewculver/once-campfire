require "test_helper"

class Message::WebhookableTest < ActiveSupport::TestCase
  setup do
    stub_webhook_receiver
  end

  test "a message is sent to the endpoints of the people in its room" do
    davids = create_webhook_endpoint(:david)
    jasons = create_webhook_endpoint(:jason)

    perform_enqueued_webhook_jobs do
      rooms(:david_and_jason).messages.create!(creator: users(:jason), body: "Between us")
    end

    assert_equal [ "message.created" ], webhook_events_for(:david).pluck(:event_type_id)
    assert_equal [ "message.created" ], webhook_events_for(:jason).pluck(:event_type_id)
    assert davids.deliveries.sole.delivered?
    assert jasons.deliveries.sole.delivered?
    assert_requested :post, WEBHOOK_TEST_URL, times: 2
  end

  test "a message isn't sent to anyone outside its room" do
    kevins = create_webhook_endpoint(:kevin)

    perform_enqueued_webhook_jobs do
      rooms(:david_and_jason).messages.create!(creator: users(:jason), body: "Between us")
      rooms(:watercooler).messages.create!(creator: users(:david), body: "Not for Kevin either")
    end

    assert_empty webhook_events_for(:kevin)
    assert_empty kevins.deliveries
    assert_not_requested :post, WEBHOOK_TEST_URL
  end

  test "nothing is enqueued for a room where nobody has an endpoint listening" do
    create_webhook_endpoint(:kevin)

    assert_no_enqueued_jobs only: Webhooks::Outgoing::GenerateJob do
      rooms(:watercooler).messages.create!(creator: users(:david), body: "Hello")
    end
  end

  test "a message isn't sent to an endpoint that listens for other events" do
    create_webhook_endpoint(:david, event_type_ids: [ "boost.created" ])

    assert_no_enqueued_jobs only: Webhooks::Outgoing::GenerateJob do
      rooms(:watercooler).messages.create!(creator: users(:david), body: "Hello")
    end
  end

  test "a message isn't sent to someone who left the room, or the account" do
    create_webhook_endpoint(:david)
    create_webhook_endpoint(:jason)

    rooms(:watercooler).memberships.revoke_from users(:david)
    users(:jason).deactivate

    perform_enqueued_webhook_jobs do
      rooms(:watercooler).messages.create!(creator: users(:bender), body: "Anyone here?")
      rooms(:david_and_jason).messages.create!(creator: users(:david), body: "Jason?")
    end

    assert_empty webhook_events_for(:jason)
    assert_equal [ rooms(:david_and_jason).id ], webhook_events_for(:david).map { it.data.dig("room", "id") }
  end

  test "a message isn't sent to someone who's been banned" do
    create_webhook_endpoint(:jason)
    users(:jason).ban

    perform_enqueued_webhook_jobs do
      rooms(:david_and_jason).messages.create!(creator: users(:david), body: "Jason?")
    end

    assert_empty webhook_events_for(:jason)

    users(:jason).unban
    perform_enqueued_webhook_jobs do
      rooms(:david_and_jason).messages.create!(creator: users(:david), body: "Welcome back")
    end

    assert_equal 1, webhook_events_for(:jason).count
  end

  test "the event says who posted the message, where, and what it says" do
    create_webhook_endpoint(:david)

    message = perform_enqueued_webhook_jobs do
      rooms(:watercooler).messages.create!(creator: users(:jason), body: "<div>Hello <strong>there</strong></div>")
    end

    event = webhook_events_for(:david).sole
    assert_equal message, event.subject
    assert_equal message.id, event.data["id"]
    assert_equal "Hello there", event.data.dig("body", "plain_text")
    assert_includes event.data.dig("body", "html"), "<strong>there</strong>"
    assert_equal({ "id" => users(:jason).id, "name" => "Jason", "role" => "administrator" }, event.data["creator"])
    assert_equal({ "id" => rooms(:watercooler).id, "name" => "All Talk" }, event.data["room"])
    assert_equal "/rooms/#{rooms(:watercooler).id}/@#{message.id}", event.data["path"]
    assert_equal message.created_at.utc.iso8601(3), event.data["created_at"]

    assert_equal "message.created", event.payload["event_type"]
    assert_equal event.uuid, event.payload["event_id"]
    assert_equal event.data, event.payload["data"]
  end

  test "an edit to what a message says is sent as an update" do
    create_webhook_endpoint(:david)
    message = Message.find(messages(:fourth).id)

    perform_enqueued_webhook_jobs do
      message.update!(body: "Edited")
    end

    event = webhook_events_for(:david).sole
    assert_equal "message.updated", event.event_type_id
    assert_equal "Edited", event.data.dig("body", "plain_text")
  end

  test "a boost touches its message, which isn't an update to it" do
    create_webhook_endpoint(:david, event_type_ids: [ "message.updated" ])

    assert_no_enqueued_jobs only: Webhooks::Outgoing::GenerateJob do
      messages(:fourth).boosts.create!(booster: users(:jason), content: "👍")
      Message.find(messages(:fourth).id).touch
    end
  end

  test "a deleted message is sent with its ID and room, and not what it said" do
    create_webhook_endpoint(:david)
    message = messages(:fourth)

    perform_enqueued_webhook_jobs do
      message.destroy!
    end

    event = webhook_events_for(:david).sole
    assert_equal "message.deleted", event.event_type_id
    assert_equal({ "id" => message.id, "room" => { "id" => rooms(:watercooler).id, "name" => "All Talk" } }, event.data)
  end

  test "an imported message isn't sent" do
    create_webhook_endpoint(:david)

    assert_no_enqueued_jobs only: Webhooks::Outgoing::GenerateJob do
      rooms(:watercooler).messages.create!(creator: users(:jason), body: "From long ago", imported: true)
    end
  end

  test "the messages of a room that's deleted aren't sent" do
    create_webhook_endpoint(:david)

    perform_enqueued_jobs only: [ Room::DestroyJob, Webhooks::Outgoing::GenerateJob, Webhooks::Outgoing::DeliveryJob ] do
      rooms(:watercooler).destroy_later
    end

    assert_not Room.exists?(rooms(:watercooler).id)
    assert_empty webhook_events_for(:david)
  end
end
