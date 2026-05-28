# frozen_string_literal: true

# name: xenforo-mirror
# about: Mirrors selected categories of a public XenForo forum into Discourse as flat topics, kept in sync.
# version: 0.1
# authors: Discourse
# url: https://github.com/xfalcox/xenforo-mirror

enabled_site_setting :xenforo_mirror_enabled

module ::XenforoMirror
  PLUGIN_NAME = "xenforo-mirror"
end

require_relative "lib/xenforo_mirror/engine"

after_initialize do
  register_topic_custom_field_type("xf_thread_id", :integer)
  register_topic_custom_field_type("xf_sync_state", :json)
  register_post_custom_field_type("xf_post_id", :integer)
  register_user_custom_field_type("xf_username", :string)
  register_user_custom_field_type("xf_user_id", :integer)
  register_category_custom_field_type("xf_node_id", :integer)

  # When the plugin is switched on, kick off an immediate poll instead of
  # waiting for the next scheduled run. Categories are seeded lazily by the
  # poll (it needs the forum titles from the RSS feeds), so nothing is created
  # here at boot.
  on(:site_setting_changed) do |name, _old, new_value|
    if name == :xenforo_mirror_enabled && new_value
      ::Jobs.enqueue(::Jobs::XenforoMirror::PollForums)
    end
  end
end
