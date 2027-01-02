module Users::WebhooksHelper
  WEBHOOK_EVENT_LABELS = {
    "message.created" => "New messages",
    "message.updated" => "Edited messages",
    "message.deleted" => "Deleted messages",
    "boost.created" => "New boosts",
    "boost.deleted" => "Removed boosts",
    "ping" => "Ping"
  }

  def webhook_event_label(event_type_id)
    WEBHOOK_EVENT_LABELS.fetch(event_type_id, event_type_id)
  end

  def webhook_events_summary(endpoint)
    if endpoint.listening_for_all_event_types?
      "Everything"
    else
      endpoint.event_type_ids.map { webhook_event_label(it) }.to_sentence
    end
  end

  def webhook_form_with(endpoint, &)
    form_with model: endpoint, scope: :webhook, url: endpoint.new_record? ? user_webhooks_path : user_webhook_path(endpoint),
      class: "flex flex-column gap", &
  end

  # Delivered, still being tried, or given up on. Nothing is sent to a webhook that's turned off.
  def webhook_delivery_status(delivery)
    if delivery.delivered?
      :delivered
    elsif delivery.endpoint.active? && delivery.still_attempting? && !delivery.attempts_schedule_period_elapsed?
      :pending
    else
      :failed
    end
  end

  def webhook_delivery_status_tag(delivery)
    icon, label = {
      delivered: [ "check.svg", "Delivered" ],
      pending: [ "refresh.svg", delivery.not_attempted? ? "Sending" : "Trying again" ],
      failed: [ "alert.svg", delivery.not_attempted? ? "Not sent" : "Failed" ]
    }.fetch(webhook_delivery_status(delivery))

    tag.span class: "flex align-center gap-half txt-small txt-nowrap" do
      image_tag(icon, aria: { hidden: "true" }, size: 16, class: "colorize--black") + tag.span(label)
    end
  end

  def webhook_attempt_result(attempt)
    case
    when attempt.still_attempting?       then "Sending"
    when attempt.response_code.to_i > 0  then [ attempt.response_code, attempt.response_message ].compact_blank.join(" ")
    else                                      "No response"
    end
  end
end
