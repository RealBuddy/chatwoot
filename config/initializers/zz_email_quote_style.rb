# Post-processing of the HTML of outgoing email replies (used by
# app/views/mailers/conversation_reply_mailer/email_reply.html.erb).
#
# 1. Quotes: replies quote the earlier thread as <blockquote>. Mail clients indent a bare
#    blockquote by ~40px per level, so long threads turn into a staircase. Give it the Gmail
#    look instead: full width with a thin grey rule on the left.
# 2. Links (only for inboxes that send through Brevo): Brevo rewrites every <a href> into a
#    long tracking redirect, which then shows up verbatim when the recipient replies. Plain-text
#    URLs are left alone by Brevo and are still made clickable by mail clients, so <a> tags are
#    flattened to text.
module EmailQuoteStyle
  STYLE = 'margin:0 0 0 .8ex;border-left:1px solid #ccc;padding-left:1ex'.freeze

  def self.apply(html, inbox: nil)
    html = html.to_s.gsub(/<blockquote(?![^>]*\sstyle=)/i, %(<blockquote style="#{STYLE}"))
    brevo?(inbox) ? flatten_links(html) : html
  end

  def self.brevo?(inbox)
    channel = inbox&.channel
    channel.respond_to?(:smtp_enabled) && channel.smtp_enabled && channel.smtp_address.to_s.include?('brevo')
  end

  def self.flatten_links(html)
    return html unless html.include?('<a')

    fragment = Nokogiri::HTML::DocumentFragment.parse(html)
    fragment.css('a').each { |link| link.replace(link_replacement(link)) }
    fragment.to_html
  end

  def self.link_replacement(link)
    return link.children if link.element_children.any?

    href = link['href'].to_s.strip
    text = link.text.strip
    return text_node(link, text) if href.blank? || href.start_with?('mailto:', 'tel:')
    return text_node(link, href) if text.blank?
    return text_node(link, text) if normalize(text) == normalize(href)

    text_node(link, "#{text} (#{href})")
  end

  def self.text_node(link, text)
    Nokogiri::XML::Text.new(text, link.document)
  end

  def self.normalize(url)
    url.downcase.sub(%r{\Ahttps?://}, '').delete_prefix('www.').chomp('/')
  end
end
