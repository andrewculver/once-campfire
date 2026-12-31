class Boost < ApplicationRecord
  include Webhooks::Outgoing::RoomIssuingModel

  belongs_to :message, touch: true
  belongs_to :booster, class_name: "User", default: -> { Current.user }

  has_one :room, through: :message

  scope :ordered, -> { order(:created_at) }

  # A boost that goes with its message is covered by the message's own event.
  def skip_generate_webhook?(action)
    destroyed_by_association.present?
  end

  def outgoing_webhook_data(api_version)
    if destroyed?
      { id: id, message: { id: message_id }, room: webhook_data_for_room }
    else
      {
        id: id,
        content: content,
        created_at: created_at.utc,
        booster: webhook_data_for_user(booster),
        message: { id: message_id, path: Rails.application.routes.url_helpers.room_at_message_path(room, message) },
        room: webhook_data_for_room
      }
    end
  end
end
