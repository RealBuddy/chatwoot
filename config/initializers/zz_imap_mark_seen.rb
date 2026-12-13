# fork-patch: opening a conversation in the dashboard also flags its emails as read in the
# mailbox. Hooked into the service the conversations controller already calls on every visit,
# so no upstream file changes.
module ImapMarkSeenOnConversationRead
  def perform
    result = super
    Imap::MarkSeenJob.perform_later(conversation.id) if user.is_a?(User) && conversation.inbox&.email?
    result
  end
end

Rails.application.config.to_prepare do
  Notification::MarkConversationReadService.prepend(ImapMarkSeenOnConversationRead)
end
