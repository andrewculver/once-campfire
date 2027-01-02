require "test_helper"

class Users::Webhooks::ReplaysControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :kevin
    users(:kevin).update_settings(time_zone: "America/Chicago")
    @endpoint = create_webhook_endpoint(:kevin)

    travel_to Time.utc(2027, 1, 5, 15, 0) do # 9:00 in Chicago
      stub_webhook_receiver
      @delivered = deliver_a_message
    end

    travel_to Time.utc(2027, 1, 5, 16, 0) do # 10:00
      stub_webhook_receiver status: 500
      @failed = deliver_a_message
    end

    travel_to Time.utc(2027, 1, 5, 18, 0) do # Noon
      @failed_later = deliver_a_message
    end

    travel_to Time.utc(2027, 1, 6, 15, 0)
    stub_webhook_receiver
  end

  test "new asks for two times, on the person's own clock" do
    get new_user_webhook_replay_url(@endpoint)

    assert_response :ok
    assert_select "input[type=datetime-local][name=?]", "replay[from]"
    assert_select "input[type=datetime-local][name=?]", "replay[to]"
    assert_select "p", text: "These are times in America/Chicago."
  end

  test "create sends again what wasn't delivered between the two times" do
    perform_enqueued_webhook_jobs do
      post user_webhook_replay_url(@endpoint), params: { replay: { from: "2027-01-05T08:30", to: "2027-01-05T11:00" } }
    end

    assert_redirected_to user_webhook_url(@endpoint)
    assert @failed.reload.delivered?
    assert_not @failed_later.reload.delivered?
    assert_equal [ 1, 11, 10 ], [ @delivered, @failed, @failed_later ].map { it.delivery_attempts.count }
  end

  test "create sends again what was delivered, too, when it's asked to" do
    perform_enqueued_webhook_jobs do
      post user_webhook_replay_url(@endpoint), params: { replay: { from: "2027-01-05T08:30", to: "2027-01-05T11:00", include_delivered: "1" } }
    end

    assert_equal [ 2, 11, 10 ], [ @delivered, @failed, @failed_later ].map { it.delivery_attempts.count }
  end

  test "create with times that are out of order, or missing, is refused" do
    assert_no_enqueued_jobs do
      post user_webhook_replay_url(@endpoint), params: { replay: { from: "2027-01-05T11:00", to: "2027-01-05T08:30" } }
      assert_response :unprocessable_content
      assert_select "[role=alert]", text: "Until has to be later than From"
      assert_select "input[name=?][value=?]", "replay[from]", "2027-01-05T11:00:00"

      post user_webhook_replay_url(@endpoint), params: { replay: { from: "", to: "yesterday" } }
      assert_response :unprocessable_content
      assert_select "[role=alert] span", text: "From is missing"
      assert_select "[role=alert] span", text: "Until is missing"
    end
  end

  test "nothing is sent again to a webhook that's turned off" do
    @endpoint.deactivate!

    get new_user_webhook_replay_url(@endpoint)
    assert_redirected_to user_webhook_url(@endpoint)

    assert_no_enqueued_jobs do
      post user_webhook_replay_url(@endpoint), params: { replay: { from: "2027-01-05T08:30", to: "2027-01-05T11:00" } }
    end
    assert_equal "Turn the webhook on to send to it again.", flash[:alert]
  end

  test "someone else's webhook can't be sent to again" do
    sign_in :david

    assert_no_enqueued_jobs do
      assert_raises(ActiveRecord::RecordNotFound) do
        post user_webhook_replay_url(@endpoint), params: { replay: { from: "2027-01-05T08:30", to: "2027-01-05T11:00" } }
      end
    end
  end

  private
    def deliver_a_message
      perform_enqueued_webhook_jobs do
        rooms(:designers).messages.create!(creator: users(:jason), body: "Hello")
      end

      @endpoint.deliveries.order(:id).last
    end
end
