# frozen_string_literal: true

module ::XenforoMirror
  # Reads a XenForo forum node's RSS feed (`<forum_url>/index.rss`) and returns
  # its recent threads. The feed is the cheapest, most robust source for the
  # "latest" threads in a category — exactly the evergreen content the demo
  # wants — so we use it for discovery instead of scraping the HTML listing.
  module ForumFeed
    ThreadRef = Struct.new(:thread_id, :url, :title, :author, :posted_at, keyword_init: true)
    Feed = Struct.new(:title, :threads, keyword_init: true)

    module_function

    def fetch(forum_url, http: HttpClient.new)
      body = http.get(feed_url_for(forum_url))
      return nil if body.blank?
      parse(body)
    end

    def feed_url_for(forum_url)
      "#{forum_url.chomp("/")}/index.rss"
    end

    def parse(xml)
      doc = Nokogiri.XML(xml)
      doc.remove_namespaces! # so <dc:creator> is reachable as "creator"

      channel_title = doc.at_xpath("//channel/title")&.text&.strip

      threads =
        doc
          .xpath("//channel/item")
          .map do |item|
            link = item.at_xpath("link")&.text&.strip
            next if link.blank?

            guid = item.at_xpath("guid")&.text&.strip
            thread_id = (guid if guid =~ /\A\d+\z/) || thread_id_from_url(link)
            next if thread_id.blank?

            ThreadRef.new(
              thread_id: thread_id.to_i,
              url: link,
              title: item.at_xpath("title")&.text&.strip,
              author: item.at_xpath("creator")&.text&.strip,
              posted_at: parse_date(item.at_xpath("pubDate")&.text),
            )
          end
          .compact

      Feed.new(title: channel_title, threads: threads)
    end

    # XenForo thread URLs look like /threads/some-slug.135477/ — the trailing
    # number is the thread id.
    def thread_id_from_url(url)
      url[%r{/threads/[^/]*?\.(\d+)}, 1]
    end

    def parse_date(str)
      return nil if str.blank?
      Time.zone.parse(str)
    rescue ArgumentError
      nil
    end
  end
end
