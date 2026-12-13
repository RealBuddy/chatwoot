# Post-processing of the HTML of outgoing email replies (used by
# app/views/mailers/conversation_reply_mailer/email_reply.html.erb).
#
# 1. Quotes: replies quote the earlier thread as <blockquote>. Mail clients indent a bare
#    blockquote by ~40px per level, so long threads turn into a staircase. Give it the Gmail
#    look instead: full width with a thin grey rule on the left.
# 2. Tracking redirects in quotes: the quote is built from the plain-text part of the incoming
#    email, where clients such as Gmail spell out every link as "text <https://…/tr/cl/…>".
#    Those Brevo/Sendinblue click-tracking URLs are dropped; the readable link next to them stays.
module EmailQuoteStyle
  STYLE = 'margin:0 0 0 .8ex;border-left:1px solid #ccc;padding-left:1ex'.freeze
  TRACKING_URL = %r{
    <?https?://[a-z0-9.-]+\.(?:sendibt\d*\.com|[a-z0-9-]*brevo\.net|sendinblue\.com)/tr/[^\s<>"]*>?
  }ix

  def self.apply(html)
    html = html.to_s.gsub(/<blockquote(?![^>]*\sstyle=)/i, %(<blockquote style="#{STYLE}"))
    strip_tracking_urls(html)
  end

  def self.strip_tracking_urls(html)
    return html unless html.match?(TRACKING_URL)

    fragment = Nokogiri::HTML::DocumentFragment.parse(html)
    fragment.css('a').each { |link| unlink_tracking(link) }
    fragment.xpath('.//text()').each { |node| node.content = node.content.gsub(TRACKING_URL, '').gsub(/[ \t]+\n/, "\n") }
    fragment.to_html
  end

  def self.unlink_tracking(link)
    return unless link['href'].to_s.match?(TRACKING_URL)

    text = link.text.strip
    return link.replace(Nokogiri::XML::Text.new(text, link.document)) unless text.empty? || text.match?(TRACKING_URL)

    trim_angle_brackets(link)
    link.remove
  end

  # "text <https://…>" — drop the angle brackets that wrapped the removed link.
  def self.trim_angle_brackets(link)
    before = link.previous_sibling
    after = link.next_sibling
    before.content = before.content.sub(/\s*<\z/, '') if before&.text?
    after.content = after.content.delete_prefix('>') if after&.text?
  end
end
