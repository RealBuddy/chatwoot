require 'rails_helper'

describe Imap::MarkSeenService do
  let(:account) { create(:account) }
  let(:channel) do
    create(:channel_email, account: account, imap_enabled: true, imap_address: 'imap.example.com', imap_port: 993,
                           imap_login: 'info@example.com', imap_password: 'secret')
  end
  let(:conversation) { create(:conversation, account: account, inbox: channel.inbox) }
  let!(:incoming) do
    create(:message, account: account, inbox: channel.inbox, conversation: conversation,
                     message_type: :incoming, source_id: 'abc123@mail.example.org')
  end
  let(:imap) { double(search: [7], store: nil) } # rubocop:disable RSpec/VerifiedDoubles
  let(:fetch_service) { double(imap_client: imap, terminate_imap_connection: nil) } # rubocop:disable RSpec/VerifiedDoubles

  before { allow(Imap::FetchEmailService).to receive(:new).and_return(fetch_service) }

  it 'flags the incoming email as seen in the mailbox' do
    described_class.new(conversation).perform

    expect(imap).to have_received(:search).with(['HEADER', 'Message-ID', 'abc123@mail.example.org'])
    expect(imap).to have_received(:store).with([7], '+FLAGS', [:Seen])
    expect(incoming.reload.additional_attributes['imap_seen']).to be(true)
  end

  it 'does not connect again once every email is flagged' do
    2.times { described_class.new(conversation).perform }

    expect(Imap::FetchEmailService).to have_received(:new).once
  end

  it 'skips outgoing messages and private notes' do
    incoming.destroy!
    create(:message, account: account, inbox: channel.inbox, conversation: conversation, message_type: :outgoing, source_id: 'out@x')

    described_class.new(conversation).perform

    expect(Imap::FetchEmailService).not_to have_received(:new)
  end

  it 'does nothing for inboxes without IMAP' do
    channel.update!(imap_enabled: false)

    described_class.new(conversation).perform

    expect(Imap::FetchEmailService).not_to have_received(:new)
  end

  it 'is enqueued when an agent opens the conversation' do
    user = create(:user, account: account)

    expect do
      Notification::MarkConversationReadService.new(user: user, account: account, conversation: conversation).perform
    end.to have_enqueued_job(Imap::MarkSeenJob).with(conversation.id)
  end
end
