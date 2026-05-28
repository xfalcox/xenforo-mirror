# frozen_string_literal: true

module ::XenforoMirror
  # Maps XenForo identifiers to the Discourse records that mirror them, via the
  # custom fields written at import time.
  module Lookup
    module_function

    def topic_for(thread_id)
      Topic.joins(:_custom_fields).find_by(
        topic_custom_fields: {
          name: "xf_thread_id",
          value: thread_id.to_s,
        },
      )
    end

    def post_for(post_id, include_trashed: true)
      scope = include_trashed ? Post.with_deleted : Post
      scope.joins(:_custom_fields).find_by(
        post_custom_fields: {
          name: "xf_post_id",
          value: post_id.to_s,
        },
      )
    end

    def user_for_xf_id(user_id)
      return nil if user_id.blank?
      User.joins(:_custom_fields).find_by(
        user_custom_fields: {
          name: "xf_user_id",
          value: user_id.to_s,
        },
      )
    end

    def user_for_xf_username(username)
      return nil if username.blank?
      User.joins(:_custom_fields).find_by(
        user_custom_fields: {
          name: "xf_username",
          value: username,
        },
      )
    end

    def category_for_node(node_id)
      return nil if node_id.blank?
      Category.joins(:_custom_fields).find_by(
        category_custom_fields: {
          name: "xf_node_id",
          value: node_id.to_s,
        },
      )
    end
  end
end
