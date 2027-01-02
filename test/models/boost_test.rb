require "test_helper"

class BoostTest < ActiveSupport::TestCase
  setup do
    stub_webhook_receiver
  end

  test "a boost is sent to the endpoints of the people in its message's room" do
    create_webhook_endpoint(:david)
    create_webhook_endpoint(:kevin)

    boost = perform_enqueued_webhook_jobs do
      messages(:fourth).boosts.create!(booster: users(:jason), content: "👍")
    end

    assert_empty webhook_events_for(:kevin)

    event = webhook_events_for(:david).sole
    assert_equal "boost.created", event.event_type_id
    assert_equal boost.id, event.data["id"]
    assert_equal "👍", event.data["content"]
    assert_equal({ "id" => users(:jason).id, "name" => "Jason", "role" => "administrator" }, event.data["booster"])
    assert_equal({ "id" => messages(:fourth).id, "path" => "/rooms/#{rooms(:watercooler).id}/@#{messages(:fourth).id}" }, event.data["message"])
    assert_equal({ "id" => rooms(:watercooler).id, "name" => "All Talk" }, event.data["room"])
  end

  test "a removed boost is sent with its ID, message and room" do
    create_webhook_endpoint(:david)
    boost = boosts(:fourth_by_bender)

    perform_enqueued_webhook_jobs do
      boost.destroy!
    end

    event = webhook_events_for(:david).sole
    assert_equal "boost.deleted", event.event_type_id
    assert_equal({ "id" => boost.id, "message" => { "id" => messages(:fourth).id }, "room" => { "id" => rooms(:watercooler).id, "name" => "All Talk" } }, event.data)
  end

  test "the boosts that go with a deleted message aren't sent, only the message is" do
    create_webhook_endpoint(:david)

    perform_enqueued_webhook_jobs do
      messages(:fourth).destroy!
    end

    assert_equal [ "message.deleted" ], webhook_events_for(:david).pluck(:event_type_id)
  end
end
