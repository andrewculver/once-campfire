# Issues webhooks for something that happens in a room, as the gem's IssuingModel does for a record with one owner.
# What happens in a room is for the people in it, so each of them who has an endpoint listening gets an event of
# their own, and nobody else gets one.
module Webhooks::Outgoing::RoomIssuingModel
  extend ActiveSupport::Concern
  include Webhooks::Outgoing::IssuingModel

  def generate_webhook(action, async: true)
    return if skip_generate_webhook?(action)

    if event_type = webhook_event_type(action)
      api_versions = webhook_endpoints_listening_for(event_type).distinct.pluck(:api_version)

      if api_versions.any?
        if async
          Webhooks::Outgoing::GenerateJob.perform_later(self, action, api_versions)
        else
          generate_webhook_perform(action, api_versions)
        end
      end
    end
  end

  def generate_webhook_perform(action, api_versions)
    event_type = webhook_event_type(action)

    api_versions.each do |api_version|
      data = outgoing_webhook_data(api_version)
      listeners = webhook_endpoints_listening_for(event_type).where(api_version: api_version)

      User.where(id: listeners.select(:user_id)).find_each do |user|
        user.webhooks_outgoing_events.create!(event_type_id: event_type.id, subject: self, data: data, api_version: api_version).deliver
      end
    end
  end

  # The record is gone by now, so its event can't wait for a job to load it.
  def generate_deleted_webhook
    generate_webhook(:deleted, async: false)
  end

  private
    def webhook_event_type(action)
      Webhooks::Outgoing::EventType.find_by(id: "#{self.class.name.underscore}.#{action}")
    end

    # Of the people in the room right now who are still part of the account. A room that's being deleted has
    # nobody left in it.
    def webhook_endpoints_listening_for(event_type)
      if room
        Webhooks::Outgoing::Endpoint.where(user: room.users.active).listening_for_event_type_id(event_type.id)
      else
        Webhooks::Outgoing::Endpoint.none
      end
    end

    def webhook_data_for_room
      { id: room.id, name: room.name }
    end

    def webhook_data_for_user(user)
      { id: user.id, name: user.name, role: user.role }
    end
end
