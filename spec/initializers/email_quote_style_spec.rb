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

  context 'with click-tracking URLs in the quoted thread' do
    let(:tracking) { 'https://baiffdbd.r.bh.d.sendibt3.com/tr/cl/uipeXS-VBX_ezrhso' }

    it 'drops the tracking URL and keeps the readable link' do
      html = '<blockquote><p>enlace: <a href="https://quehayhoy.es">https://quehayhoy.es</a> ' \
             "&lt;<a href=\"#{tracking}\">#{tracking}</a>&gt;</p></blockquote>"
      result = described_class.apply(html)

      expect(result).to include('https://quehayhoy.es')
      expect(result).not_to include('sendibt3')
    end

    it 'drops tracking URLs written as plain text' do
      result = described_class.apply("<p>see https://quehayhoy.es <#{tracking}></p>".gsub('<h', '&lt;h').sub('></p>', '&gt;</p>'))

      expect(result).not_to include('sendibt3')
      expect(result).to include('see https://quehayhoy.es')
    end

    it 'keeps the text of a tracked link with readable text' do
      result = described_class.apply(%(<p><a href="https://x.r.tsp1-brevo.net/tr/mr/abc">View in browser</a></p>))

      expect(result).to include('View in browser')
      expect(result).not_to include('brevo.net')
    end

    it 'leaves ordinary links alone' do
      html = '<p><a href="https://example.com/a">details</a></p>'

      expect(described_class.apply(html)).to eq(html)
    end
  end

  describe '.plain_text' do
    it 'spells out markdown links and drops tracking URLs' do
      text = "Ver [detalles](https://example.com/a) y [https://example.com](https://example.com)\n" \
             "> enlace: https://quehayhoy.es <https://a.r.bh.d.sendibt3.com/tr/cl/xyz>\n" \
             '> [View in browser](https://b.r.tsp1-brevo.net/tr/mr/abc)'

      result = described_class.plain_text(text)

      expect(result).to include('Ver detalles (https://example.com/a) y https://example.com')
      expect(result).to include('> enlace: https://quehayhoy.es')
      expect(result).not_to include('sendibt3')
      expect(result).to end_with('> View in browser')
    end
  end
end
