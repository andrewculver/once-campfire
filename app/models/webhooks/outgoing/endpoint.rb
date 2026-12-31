# The gem's endpoint, which leaves this class to the app so that it can be made the app's own.
class Webhooks::Outgoing::Endpoint < ApplicationRecord
  include Webhooks::Outgoing::EndpointSupport
  include Webhooks::Outgoing::EndpointDeactivatable

  validate :some_event_type_chosen

  scope :ordered, -> { order("LOWER(name)") }

  # The gem asks this of PostgreSQL. An endpoint that lists no event types gets them all.
  def self.listening_for_event_type_id(event_type_id)
    where("#{quoted_table_name}.event_type_ids = '[]' or exists (select 1 from json_each(#{quoted_table_name}.event_type_ids) where value = ?)", event_type_id)
  end

  def listening_for_all_event_types?
    event_type_ids.blank?
  end

  def listening_for?(event_type_id)
    !@no_event_type_chosen && (listening_for_all_event_types? || event_type_ids.include?(event_type_id))
  end

  # The form has a switch for each event type. All of them on is saved as none listed, which gets the endpoint the
  # event types that are added later too. None of them on is refused, as it would be saved the same way.
  def chosen_event_type_ids=(ids)
    ids = Array(ids).compact_blank
    @no_event_type_chosen = ids.empty?

    self.event_type_ids = (valid_event_types.map(&:id) - ids).empty? ? [] : ids
  end

  # The emails about an endpoint that keeps failing link to its page.
  def notification_url(routes)
    routes.user_webhook_url(self)
  end

  private
    def some_event_type_chosen
      errors.add :base, :no_event_type_chosen if @no_event_type_chosen
    end
end
