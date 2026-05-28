# frozen_string_literal: true

module ::Jobs
  module XenforoMirror
    # Imports or re-syncs one thread. Idempotent (see ThreadImporter), so it is
    # used both for the initial import and for appending newly seen replies.
    class ImportThread < ::Jobs::Base
      def execute(args)
        return unless SiteSetting.xenforo_mirror_enabled

        thread_id = args[:thread_id]
        thread_url = args[:thread_url]
        return if thread_id.blank? || thread_url.blank?

        ::XenforoMirror::ThreadImporter.new(
          thread_id: thread_id,
          thread_url: thread_url,
          forum_url: args[:forum_url],
          fallback_title: args[:fallback_title],
          last_activity: args[:last_activity],
        ).import!
      end
    end
  end
end
