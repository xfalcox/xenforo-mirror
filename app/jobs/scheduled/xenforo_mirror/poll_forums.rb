# frozen_string_literal: true

module ::Jobs
  module XenforoMirror
    # Every few minutes, read each configured forum's RSS feed, make sure its
    # Discourse category exists, and enqueue an ImportThread for any thread that
    # is new or has had activity since we last synced it.
    class PollForums < ::Jobs::Scheduled
      every 5.minutes
      cluster_concurrency 1

      def execute(_args)
        return unless SiteSetting.xenforo_mirror_enabled

        http = ::XenforoMirror::HttpClient.new
        limit = SiteSetting.xenforo_mirror_max_threads_per_forum

        SiteSetting
          .xenforo_mirror_forum_urls
          .split("|")
          .map(&:strip)
          .reject(&:blank?)
          .each { |forum_url| poll_forum(forum_url, http, limit) }
      end

      private

      def poll_forum(forum_url, http, limit)
        feed = ::XenforoMirror::ForumFeed.fetch(forum_url, http: http)
        return if feed.nil?

        category = ::XenforoMirror::CategorySeeder.ensure!(forum_url, name: feed.title)
        return if category.nil?

        enqueued = 0
        feed
          .threads
          .first(limit)
          .each do |ref|
            topic = ::XenforoMirror::Lookup.topic_for(ref.thread_id)
            next if topic && !thread_changed?(topic, ref)

            ::Jobs.enqueue(
              ::Jobs::XenforoMirror::ImportThread,
              thread_id: ref.thread_id,
              thread_url: ref.url,
              forum_url: forum_url,
              fallback_title: ref.title,
              last_activity: ref.posted_at&.to_i,
            )
            enqueued += 1
          end

        if enqueued > 0
          Rails.logger.info(
            "XenforoMirror: polled #{forum_url} threads=#{feed.threads.size} enqueued=#{enqueued}",
          )
        end
      end

      # The feed's pubDate is the thread's last-activity time. Re-import only when
      # it is newer than what we recorded on the last sync.
      def thread_changed?(topic, ref)
        return true if ref.posted_at.nil?
        state = topic.custom_fields["xf_sync_state"]
        state = JSON.parse(state) if state.is_a?(String)
        last = state.is_a?(Hash) ? state["last_activity"] : nil
        last.blank? || ref.posted_at.to_i > last.to_i
      end
    end
  end
end
