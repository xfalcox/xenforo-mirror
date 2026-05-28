# frozen_string_literal: true

module ::XenforoMirror
  # Converts a XenForo post's rendered HTML (the contents of `.bbWrapper`) into
  # Markdown suitable for Discourse. XenForo serves already-rendered HTML rather
  # than raw bbcode, so we normalise a few XenForo-specific constructs and then
  # hand off to core's HtmlToMarkdown:
  #
  #   * link/media "unfurl" cards become the bare URL, so Discourse oneboxes them;
  #   * images served through XenForo's /proxy.php are rewritten to the origin URL;
  #   * site-relative links and images are made absolute against the forum base URL;
  #   * quote/embed chrome ("Click to expand", scripts) is stripped.
  module ContentConverter
    module_function

    def to_markdown(html, base_url: SiteSetting.xenforo_mirror_base_url)
      return "" if html.blank?

      doc = Nokogiri.HTML5("<body>#{html}</body>")
      body = doc.at("body")
      return "" if body.nil?

      unwrap_unfurls(body)
      strip_chrome(body)
      rewrite_proxied_images(body)
      absolutize(body, base_url)

      HtmlToMarkdown.new(body.to_html).to_markdown
    end

    # Link/media preview cards carry the real destination in data-url. Replace
    # the whole card with that URL on its own line so Discourse can onebox it.
    def unwrap_unfurls(body)
      body
        .css(".bbCodeBlock--unfurl, .bbCodeBlock--media, .js-unfurl")
        .each do |card|
          url = card["data-url"].presence
          if url
            card.replace(Nokogiri::XML::Text.new("\n#{url}\n", body.document))
          else
            card.remove
          end
        end
    end

    def strip_chrome(body)
      body.css("script, style, .bbCodeBlock-expand, .js-unfurl-loader").each(&:remove)
    end

    def rewrite_proxied_images(body)
      body
        .css("img")
        .each do |img|
          src = img["src"].to_s
          next if src.exclude?("/proxy.php")

          query =
            begin
              URI.parse(src).query
            rescue StandardError
              nil
            end
          next if query.blank?

          original = URI.decode_www_form(query).to_h["image"]
          img["src"] = original if original.present?
        end
    end

    def absolutize(body, base_url)
      root = base_url.to_s.chomp("/")
      return if root.blank?

      body
        .css("a[href]")
        .each { |a| a["href"] = "#{root}#{a["href"]}" if a["href"].to_s.start_with?("/") }
      body
        .css("img[src]")
        .each { |img| img["src"] = "#{root}#{img["src"]}" if img["src"].to_s.start_with?("/") }
    end
  end
end
