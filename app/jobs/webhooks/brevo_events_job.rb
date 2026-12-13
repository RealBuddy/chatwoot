class Webhooks::BrevoEventsJob < ApplicationJob
  queue_as :default

  def perform(events)
    Array.wrap(events).each do |event|
      Brevo::EmailEventService.new(event).perform
    rescue StandardError => e
      ChatwootExceptionTracker.new(e).capture_exception
    end
  end
end
