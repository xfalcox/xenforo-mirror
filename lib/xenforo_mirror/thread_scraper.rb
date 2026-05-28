# frozen_string_literal: true

module ::XenforoMirror
  # Fetches a XenForo thread (across all of its pages) and extracts the ordered
  # list of posts. The first post is the thread starter (the OP), which becomes
  # the Discourse topic; the rest become flat replies.
  class ThreadScraper
    Post = Struct.new(:post_id, :author, :user_id, :posted_at, :html, keyword_init: true)
    ThreadData = Struct.new(:thread_id, :title, :posts, keyword_init: true)

    MAX_PAGES = 50

    def initialize(http: HttpClient.new)
      @http = http
    end

    def scrape(thread_url, thread_id: nil)
      first_body = @http.get(thread_url)
      return nil if first_body.blank?

      doc = Nokogiri.HTML5(first_body)
      title = doc.at_css("h1.p-title-value")&.text&.strip
      posts = parse_posts(doc)

      last_page = [last_page_number(doc), MAX_PAGES].min
      (2..last_page).each do |page|
        body = @http.get(page_url(thread_url, page))
        next if body.blank?
        posts.concat(parse_posts(Nokogiri.HTML5(body)))
      end

      thread_id ||= thread_url[%r{/threads/[^/]*?\.(\d+)}, 1]&.to_i
      ThreadData.new(thread_id: thread_id, title: title, posts: posts)
    end

    private

    def parse_posts(doc)
      doc
        .css("article.message--post")
        .map do |article|
          post_id = article["data-content"].to_s[/post-(\d+)/, 1]&.to_i
          next if post_id.nil?

          body_node = article.at_css(".message-body .bbWrapper")
          next if body_node.nil?

          Post.new(
            post_id: post_id,
            author: article["data-author"].presence,
            user_id: article.at_css("[data-user-id]")&.[]("data-user-id")&.to_i,
            posted_at: parse_time(article.at_css("time.u-dt")&.[]("datetime")),
            html: body_node.inner_html,
          )
        end
        .compact
    end

    # XenForo paginates threads at /threads/slug.id/page-N.
    def page_url(thread_url, page)
      "#{thread_url.chomp("/")}/page-#{page}"
    end

    def last_page_number(doc)
      pages = doc.css(".pageNav-main .pageNav-page a").map { |a| a.text.to_i }
      pages.max&.clamp(1, MAX_PAGES) || 1
    end

    def parse_time(str)
      return nil if str.blank?
      Time.zone.parse(str)
    rescue ArgumentError
      nil
    end
  end
end
