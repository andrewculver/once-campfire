module Message::Webhookable
  extend ActiveSupport::Concern
  include Webhooks::Outgoing::RoomIssuingModel

  # Imports bring in messages that were posted long ago. A boost, an attachment or a video's copy for playback
  # touches the message, and only an edit to what it says is an update.
  def skip_generate_webhook?(action)
    imported? || (action == :updated && !body_edited?)
  end

  # A deleted message is named, and what it said isn't repeated.
  def outgoing_webhook_data(api_version)
    if destroyed?
      { id: id, room: webhook_data_for_room }
    else
      {
        id: id,
        created_at: created_at.utc,
        updated_at: updated_at.utc,
        body: { plain_text: plain_text_body, html: body.to_s },
        creator: webhook_data_for_user(creator),
        room: webhook_data_for_room,
        path: Rails.application.routes.url_helpers.room_at_message_path(room, self)
      }
    end
  end

  private
    def body_edited?
      association(:rich_text_body).loaded? && rich_text_body&.saved_change_to_body?
    end
end
