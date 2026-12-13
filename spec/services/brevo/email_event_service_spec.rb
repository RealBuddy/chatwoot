require 'rails_helper'

describe Brevo::EmailEventService do
  let(:account) { create(:account) }
  let(:channel) { create(:channel_email, account: account) }
  let(:inbox) { channel.inbox }
  let(:contact) { create(:contact, account: account, email: 'ayto@example.org') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:sent_at) { 10.minutes.ago }
  let!(:message) do
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, created_at: sent_at)
  end
  let(:message_id) { "conversation/#{conversation.uuid}/messages/#{message.id}@example.com" }

  def event(name, at, extra = {})
    { 'event' => name, 'email' => contact.email, 'message-id' => message_id, 'ts_epoch' => (at.to_f * 1000).to_i }.merge(extra)
  end

  def perform(name, at, extra = {})
    described_class.new(event(name, at, extra)).perform
  end

  def notes
    conversation.messages.where(private: true).order(:id).pluck(:content)
  end

  it 'ignores the request event' do
    perform('request', sent_at)
    expect(message.reload.status).to eq('sent')
    expect(notes).to be_empty
  end

  it 'marks the message delivered and adds one private note' do
    perform('delivered', sent_at + 4.seconds)
    perform('delivered', sent_at + 4.seconds)

    expect(message.reload.status).to eq('delivered')
    expect(notes.size).to eq(1)
    expect(notes.first).to include('Доставлено')
  end

  it 'does not mark read for an open right after sending (mail scanner)' do
    perform('delivered', sent_at + 4.seconds)
    perform('unique_opened', sent_at + 7.seconds, 'user_agent' => 'scanner')

    expect(message.reload.status).to eq('delivered')
    expect(notes.last).to include('сканер')
  end

  it 'marks read for a later open and notes only the first one' do
    perform('opened', sent_at + 5.minutes, 'device_used' => 'DESKTOP')
    perform('opened', sent_at + 6.minutes)

    expect(message.reload.status).to eq('read')
    expect(notes.size).to eq(1)
    expect(notes.last).to include('Открыто', 'DESKTOP')
  end

  it 'never downgrades read back to delivered' do
    perform('opened', sent_at + 5.minutes)
    perform('delivered', sent_at + 6.minutes)

    expect(message.reload.status).to eq('read')
  end

  it 'notes proxy opens without marking read' do
    perform('proxy_open', sent_at + 5.minutes)

    expect(message.reload.status).to eq('sent')
    expect(notes.last).to include('прокси')
  end

  it 'notes a soft bounce with its reason and keeps the status' do
    perform('soft_bounce', sent_at + 1.minute, 'reason' => 'mailbox full')

    expect(message.reload.status).to eq('sent')
    expect(notes.last).to include('mailbox full')
  end

  it 'fails the message on a hard bounce with the reason as external error' do
    perform('hard_bounce', sent_at + 1.minute, 'reason' => '550 user unknown')

    expect(message.reload.status).to eq('failed')
    expect(message.external_error).to include('550 user unknown')
  end

  it 'labels the conversation and flags the contact on unsubscribe' do
    perform('unsubscribed', sent_at + 1.hour)

    expect(conversation.reload.label_list).to include('unsubscribe')
    expect(contact.reload.custom_attributes['email_unsubscribed']).to be(true)
  end

  it 'accepts a message-id wrapped in angle brackets' do
    described_class.new(event('delivered', sent_at + 4.seconds).merge('message-id' => "<#{message_id}>")).perform

    expect(message.reload.status).to eq('delivered')
  end

  it 'ignores a message-id whose conversation uuid does not match' do
    other = "conversation/#{SecureRandom.uuid}/messages/#{message.id}@example.com"
    described_class.new(event('delivered', sent_at).merge('message-id' => other)).perform

    expect(message.reload.status).to eq('sent')
    expect(notes).to be_empty
  end

  it 'ignores mail Chatwoot did not send' do
    described_class.new(event('delivered', sent_at).merge('message-id' => '201798300811.5787683@relay.example.com')).perform

    expect(notes).to be_empty
  end

  it 'ignores messages outside email inboxes' do
    api_inbox = create(:inbox, account: account)
    api_conversation = create(:conversation, account: account, inbox: api_inbox)
    api_message = create(:message, account: account, inbox: api_inbox, conversation: api_conversation, message_type: :outgoing)
    mid = "conversation/#{api_conversation.uuid}/messages/#{api_message.id}@example.com"
    described_class.new(event('delivered', sent_at).merge('message-id' => mid)).perform

    expect(api_message.reload.status).to eq('sent')
  end

  it 'creates private notes that are never sent to the contact' do
    perform('delivered', sent_at + 4.seconds)
    note = conversation.messages.where(private: true).last

    expect(note).to be_outgoing
    expect(note.source_id).to be_nil
  end
end
