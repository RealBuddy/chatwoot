# Applies one Brevo transactional webhook event to the Chatwoot email message it belongs to.
#
# Chatwoot sends every email with Message-ID <conversation/{uuid}/messages/{id}@domain> and Brevo
# reports that same value as "message-id", so the event maps to exactly one message. Events for
# mail Chatwoot did not send (other apps on the same Brevo account) do not match and are ignored.
class Brevo::EmailEventService
  MESSAGE_ID_PATTERN = %r{\Aconversation/(?<uuid>[0-9a-f-]{36})/messages/(?<id>\d+)@}i

  # An open this soon after sending is almost always a mail scanner, not a person.
  SCANNER_WINDOW = 60.seconds
  HISTORY_LIMIT = 50
  TIME_ZONE = 'Europe/Madrid'.freeze
  UNSUBSCRIBE_LABEL = 'unsubscribe'.freeze

  OPEN_EVENTS = %w[opened unique_opened].freeze
  PROXY_OPEN_EVENTS = %w[proxy_open unique_proxy_open].freeze
  FAILED_EVENTS = %w[hard_bounce blocked invalid_email error].freeze
  # Repeats of these (every re-open, Brevo re-sends) only update history, not the conversation.
  ONCE_PER_MESSAGE_EVENTS = (%w[delivered] + OPEN_EVENTS + PROXY_OPEN_EVENTS).freeze
  HANDLED_EVENTS = (%w[delivered soft_bounce deferred spam click unsubscribed] +
                    OPEN_EVENTS + PROXY_OPEN_EVENTS + FAILED_EVENTS).freeze

  NOTE_TEMPLATES = {
    'delivered' => '📬 Доставлено %<at>s',
    'proxy_open' => '🛡 Картинки загружены через прокси %<at>s (Gmail/Apple). Это не значит, что письмо прочитали%<device>s',
    'unique_proxy_open' => '🛡 Картинки загружены через прокси %<at>s (Gmail/Apple). Это не значит, что письмо прочитали%<device>s',
    'click' => '🔗 Переход по ссылке %<at>s: %<link>s%<device>s',
    'soft_bounce' => '⚠️ Временный отказ (soft bounce) %<at>s: %<reason>s. Brevo повторит попытку',
    'deferred' => '⏳ Доставка отложена %<at>s: %<reason>s',
    'spam' => '🚫 Получатель пометил письмо как спам %<at>s',
    'unsubscribed' => '🔕 Получатель нажал «отписаться» %<at>s. Больше не писать'
  }.freeze

  def initialize(event)
    @event = event.to_h.stringify_keys
  end

  def perform
    return unless HANDLED_EVENTS.include?(event_name)

    message = find_message
    return if message.blank?

    message.with_lock do
      next if already_recorded?(message)

      first_of_kind = first_of_kind?(message)
      record_event(message)
      update_status(message)
      create_note(message) if note_wanted?(first_of_kind)
    end
    handle_unsubscribe(message) if event_name == 'unsubscribed'
  end

  private

  attr_reader :event

  def event_name
    event['event'].to_s
  end

  def find_message
    match = MESSAGE_ID_PATTERN.match(event['message-id'].to_s.strip.delete('<>'))
    return if match.blank?

    message = Message.find_by(id: match[:id])
    message if trackable?(message, match[:uuid])
  end

  def trackable?(message, conversation_uuid)
    return false if message.blank? || message.private?
    return false unless message.outgoing? || message.template?

    message.inbox.channel_type == 'Channel::Email' && message.conversation.uuid.casecmp?(conversation_uuid)
  end

  def event_time
    @event_time ||= if event['ts_epoch'].present?
                      Time.zone.at(event['ts_epoch'].to_i / 1000.0)
                    elsif event['ts_event'].present? || event['ts'].present?
                      Time.zone.at((event['ts_event'] || event['ts']).to_i)
                    else
                      Time.zone.now
                    end
  end

  def event_key
    [event_name, event['ts_epoch'] || event['ts_event'] || event['ts'], event['link']].compact.join(':')
  end

  def history(message)
    Array(message.additional_attributes&.dig('brevo_events'))
  end

  def already_recorded?(message)
    history(message).any? { |entry| entry['key'] == event_key }
  end

  def first_of_kind?(message)
    kind = event_kind(message)
    history(message).none? { |entry| (entry['kind'] || entry['event']) == kind }
  end

  def event_kind(message)
    return (scanner_open?(message) ? 'open_scanner' : 'open') if OPEN_EVENTS.include?(event_name)
    return 'proxy_open' if PROXY_OPEN_EVENTS.include?(event_name)

    event_name
  end

  def record_event(message)
    attributes = (message.additional_attributes || {}).dup
    entry = { 'event' => event_name, 'kind' => event_kind(message), 'at' => event_time.iso8601, 'key' => event_key }
    attributes['brevo_events'] = (history(message) + [entry]).last(HISTORY_LIMIT)
    message.update!(additional_attributes: attributes)
  end

  def update_status(message)
    status, error = new_status(message)
    return if status.blank?

    Messages::StatusUpdateService.new(message, status, error).perform
  end

  def new_status(message)
    return ['delivered'] if event_name == 'delivered'
    return ['failed', failure_text] if FAILED_EVENTS.include?(event_name)
    return ['read'] if OPEN_EVENTS.include?(event_name) && !scanner_open?(message)

    nil
  end

  def scanner_open?(message)
    event_time - message.created_at < SCANNER_WINDOW
  end

  def note_wanted?(first_of_kind)
    return first_of_kind if ONCE_PER_MESSAGE_EVENTS.include?(event_name)

    true
  end

  def create_note(message)
    message.conversation.messages.create!(
      account_id: message.account_id,
      inbox_id: message.inbox_id,
      message_type: :outgoing,
      private: true,
      content: note_text(message),
      content_attributes: { brevo_event: event_name, brevo_message_id: message.id }
    )
  end

  def note_text(message)
    sent = local(message.created_at)
    "#{note_body(message)}\n— Brevo · письмо от #{sent} → #{event['email']}"
  end

  def note_body(message)
    return open_note(message) if OPEN_EVENTS.include?(event_name)
    return "⛔ #{failure_text} #{local(event_time)}" unless NOTE_TEMPLATES.key?(event_name)

    format(NOTE_TEMPLATES[event_name], at: local(event_time), link: event['link'], reason: reason, device: device_suffix)
  end

  def open_note(message)
    if scanner_open?(message)
      seconds = (event_time - message.created_at).round
      "👁 Открытие через #{seconds} с после отправки — похоже на сканер почты, «прочитано» не ставлю#{device_suffix}"
    else
      "👁 Открыто #{local(event_time)}#{device_suffix}"
    end
  end

  def failure_text
    case event_name
    when 'hard_bounce' then "Не доставлено (hard bounce): #{reason}"
    when 'blocked' then 'Brevo заблокировал отправку: адрес в блок-листе Brevo'
    when 'invalid_email' then 'Неверный адрес получателя'
    else "Ошибка отправки Brevo#{": #{event['reason']}" if event['reason'].present?}"
    end
  end

  def reason
    event['reason'].presence || 'причина не указана'
  end

  def device_suffix
    details = [event['device_used'], event['user_agent']].compact_blank
    details.any? ? " · #{details.join(' · ')}" : ''
  end

  def local(time)
    time.in_time_zone(TIME_ZONE).strftime('%d.%m.%Y %H:%M:%S')
  end

  def handle_unsubscribe(message)
    conversation = message.conversation
    conversation.account.labels.find_or_create_by!(title: UNSUBSCRIBE_LABEL)
    conversation.add_labels([UNSUBSCRIBE_LABEL]) unless conversation.label_list.include?(UNSUBSCRIBE_LABEL)

    contact = conversation.contact
    return if contact.blank?

    contact.update!(custom_attributes: (contact.custom_attributes || {}).merge(
      'email_unsubscribed' => true, 'email_unsubscribed_at' => event_time.iso8601
    ))
  end
end
