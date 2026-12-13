# Outgoing email replies quote the earlier thread as <blockquote>. Mail clients indent a
# bare blockquote by ~40px per level, so long threads turn into a staircase. Give it the
# Gmail look instead: full width with a thin grey rule on the left.
module EmailQuoteStyle
  STYLE = 'margin:0 0 0 .8ex;border-left:1px solid #ccc;padding-left:1ex'.freeze

  def self.apply(html)
    html.to_s.gsub(/<blockquote(?![^>]*\sstyle=)/i, %(<blockquote style="#{STYLE}"))
  end
end
