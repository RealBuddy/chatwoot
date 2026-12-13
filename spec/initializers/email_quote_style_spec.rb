require 'rails_helper'

describe EmailQuoteStyle do
  it 'styles bare blockquotes like Gmail' do
    html = described_class.apply('<p>Hi</p><blockquote><p>old</p><blockquote>older</blockquote></blockquote>')

    expect(html.scan('<blockquote style="margin:0 0 0 .8ex;').size).to eq(2)
  end

  it 'keeps a blockquote that already has a style' do
    html = '<blockquote style="margin:0">quoted</blockquote>'

    expect(described_class.apply(html)).to eq(html)
  end

  it 'handles nil' do
    expect(described_class.apply(nil)).to eq('')
  end

  context 'with a Brevo inbox' do
    let(:brevo_inbox) do
      create(:channel_email, smtp_enabled: true, smtp_address: 'smtp-relay.brevo.com', smtp_port: 587).inbox
    end
    let(:other_inbox) do
      create(:channel_email, smtp_enabled: true, smtp_address: 'smtp.example.com', smtp_port: 587).inbox
    end
    let(:html) do
      '<p>See <a href="https://example.com/a">details</a>, <a href="https://example.com">https://example.com</a> ' \
        'and <a href="mailto:x@example.com">x@example.com</a>. <a href="https://example.com">Example.com</a></p>'
    end

    it 'turns links into plain text so Brevo does not rewrite them' do
      result = described_class.apply(html, inbox: brevo_inbox)

      expect(result).not_to include('<a')
      expect(result).to include('details (https://example.com/a)', 'https://example.com and', 'x@example.com.', 'Example.com</p>')
    end

    it 'keeps links for inboxes that do not send through Brevo' do
      expect(described_class.apply(html, inbox: other_inbox)).to include('<a href="https://example.com/a">')
    end

    it 'keeps images that were wrapped in links' do
      result = described_class.apply('<a href="https://example.com"><img src="https://example.com/logo.png"></a>', inbox: brevo_inbox)

      expect(result).to include('<img')
      expect(result).not_to include('<a')
    end
  end
end
