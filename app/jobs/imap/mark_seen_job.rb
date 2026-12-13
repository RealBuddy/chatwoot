# fork-patch: see Imap::MarkSeenService
class Imap::MarkSeenJob < ApplicationJob
  queue_as :low

  def perform(conversation_id)
    Imap::MarkSeenService.new(Conversation.find_by(id: conversation_id)).perform
  rescue Net::IMAP::Error, IOError, SystemCallError, OpenSSL::SSL::SSLError => e
    Rails.logger.warn("[IMAP::MARK_SEEN] conversation #{conversation_id}: #{e.class} #{e.message}")
  end
end
