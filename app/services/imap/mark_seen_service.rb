# fork-patch: when an agent opens an email conversation in Chatwoot, flag its incoming emails
# as \Seen in the mailbox (Chatwoot itself only reads mail with BODY.PEEK and never syncs back).
class Imap::MarkSeenService
  LOOKBACK = 90.days
  FLAG = 'imap_seen'.freeze

  def initialize(conversation)
    @conversation = conversation
    @channel = conversation&.inbox&.channel
  end

  def perform
    return unless trackable?

    messages = pending_messages.to_a
    return if messages.empty?

    with_imap { |imap| messages.each { |message| mark_seen(imap, message) } }
  end

  private

  attr_reader :conversation, :channel

  def trackable?
    channel.is_a?(Channel::Email) && channel.imap_enabled
  end

  def pending_messages
    conversation.messages.incoming
                .where.not(source_id: [nil, ''])
                .where('messages.created_at > ?', LOOKBACK.ago)
                .where("COALESCE(messages.additional_attributes ->> '#{FLAG}', 'false') <> 'true'")
  end

  def mark_seen(imap, message)
    sequence_numbers = imap.search(['HEADER', 'Message-ID', message.source_id])
    imap.store(sequence_numbers, '+FLAGS', [:Seen]) if sequence_numbers.present?
    # rubocop:disable Rails/SkipsModelValidations
    message.update_columns(additional_attributes: (message.additional_attributes || {}).merge(FLAG => true))
    # rubocop:enable Rails/SkipsModelValidations
  end

  def with_imap
    service = fetch_service_class.new(channel: channel)
    yield service.send(:imap_client)
  ensure
    service&.send(:terminate_imap_connection)
  end

  def fetch_service_class
    return Imap::MicrosoftFetchEmailService if channel.microsoft?
    return Imap::GoogleFetchEmailService if channel.google?

    Imap::FetchEmailService
  end
end
