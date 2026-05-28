# frozen_string_literal: true

module ::XenforoMirror
  # Imports (or re-syncs) a single XenForo thread into Discourse as a flat topic:
  # the thread starter becomes the topic's first post, every later post becomes a
  # normal reply. Idempotent — existing posts are matched by `xf_post_id` and
  # skipped — so the same job both performs the initial import and appends newly
  # seen replies on later polls.
  class ThreadImporter
    def initialize(
      thread_id:,
      thread_url:,
      forum_url:,
      fallback_title: nil,
      last_activity: nil,
      scraper: ThreadScraper.new
    )
      @thread_id = thread_id.to_i
      @thread_url = thread_url
      @forum_url = forum_url
      @fallback_title = fallback_title
      @last_activity = last_activity
      @scraper = scraper
    end

    def import!
      DistributedMutex.synchronize("xenforo_mirror:thread:#{@thread_id}", validity: 10.minutes) do
        import_with_lock
      end
    end

    private

    def import_with_lock
      data = @scraper.scrape(@thread_url, thread_id: @thread_id)
      if data.nil? || data.posts.empty?
        Rails.logger.warn(
          "XenforoMirror: no posts scraped for thread #{@thread_id} (#{@thread_url})",
        )
        return nil
      end

      category = CategorySeeder.ensure!(@forum_url)
      if category.nil?
        Rails.logger.warn(
          "XenforoMirror: no category for forum #{@forum_url}; skipping thread #{@thread_id}",
        )
        return nil
      end

      op, *replies = data.posts
      topic_post = ensure_topic(data, op, category)
      return nil unless topic_post

      created = ensure_replies(topic_post, replies)
      update_sync_state(topic_post.topic)

      Rails.logger.info(
        "XenforoMirror: synced thread #{@thread_id} topic_id=#{topic_post.topic_id} " \
          "new_replies=#{created} total_posts=#{data.posts.size}",
      )
      topic_post
    end

    def ensure_topic(data, op, category)
      existing = Lookup.topic_for(@thread_id)
      return existing.first_post if existing

      raw = ContentConverter.to_markdown(op.html)
      raw = "[#{I18n.t("xenforo_mirror.default_category_name")}]" if raw.blank?
      author = UserImporter.find_or_create(username: op.author, user_id: op.user_id)
      title = data.title.presence || @fallback_title.presence || "Thread #{@thread_id}"

      creator =
        PostCreator.new(
          author,
          title: title,
          raw: raw,
          category: category.id,
          created_at: op.posted_at || Time.now,
          skip_validations: true,
          import_mode: true,
          custom_fields: {
            "xf_thread_id" => @thread_id.to_s,
            "xf_post_id" => op.post_id.to_s,
          },
        )
      post = creator.create
      if creator.errors.present?
        Rails.logger.warn(
          "XenforoMirror: failed to create topic for thread #{@thread_id}: #{creator.errors.full_messages.join(", ")}",
        )
        return nil
      end

      Permalink.find_or_create_by(url: "threads/#{@thread_id}", topic_id: post.topic_id)
      # import_mode skips PostCreator's post-processing, so links/images in the
      # body are never oneboxed/cooked. Trigger it explicitly.
      post.trigger_post_process(new_post: true)
      post
    end

    def ensure_replies(topic_post, replies)
      created = 0
      replies.each do |reply|
        next if Lookup.post_for(reply.post_id)

        raw = ContentConverter.to_markdown(reply.html)
        next if raw.blank?

        author = UserImporter.find_or_create(username: reply.author, user_id: reply.user_id)
        creator =
          PostCreator.new(
            author,
            topic_id: topic_post.topic_id,
            raw: raw,
            created_at: reply.posted_at || Time.now,
            skip_validations: true,
            import_mode: true,
            custom_fields: {
              "xf_post_id" => reply.post_id.to_s,
            },
          )
        post = creator.create
        if creator.errors.present?
          Rails.logger.warn(
            "XenforoMirror: failed to create reply #{reply.post_id} in thread #{@thread_id}: #{creator.errors.full_messages.join(", ")}",
          )
          next
        end

        post.trigger_post_process(new_post: true)
        created += 1
      end
      created
    end

    def update_sync_state(topic)
      state = { "last_synced_at" => Time.now.to_i }
      state["last_activity"] = @last_activity.to_i if @last_activity
      topic.upsert_custom_fields("xf_sync_state" => state.to_json)
    end
  end
end
