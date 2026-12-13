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
end
