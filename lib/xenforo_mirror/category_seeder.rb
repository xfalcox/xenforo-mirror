# frozen_string_literal: true

module ::XenforoMirror
  # Ensures each mirrored forum URL has a matching Discourse category, keyed on
  # the XenForo node id (parsed from the URL, e.g. .../forums/changelog.10/ -> 10).
  module CategorySeeder
    module_function

    def ensure!(forum_url, name: nil)
      node_id = node_id_from_url(forum_url)
      return nil if node_id.blank?

      existing = Lookup.category_for_node(node_id)
      return existing if existing

      DistributedMutex.synchronize("xenforo_mirror:category:#{node_id}", validity: 5.minutes) do
        Lookup.category_for_node(node_id) || create!(forum_url, node_id, name)
      end
    end

    def create!(forum_url, node_id, name)
      display_name = name.presence || default_name(forum_url)

      category =
        Category.create!(
          name: display_name,
          user: Discourse.system_user,
          custom_fields: {
            "xf_node_id" => node_id,
          },
        )

      slug = forum_url[%r{/forums/([^/]+?)\.\d+}, 1]
      if slug
        Permalink.find_or_create_by(url: "forums/#{slug}.#{node_id}", category_id: category.id)
      end

      Rails.logger.info(
        "XenforoMirror: created category '#{display_name}' id=#{category.id} for node #{node_id}",
      )
      category
    end

    def node_id_from_url(forum_url)
      forum_url.to_s[%r{/forums/[^/]*?\.(\d+)}, 1]
    end

    def default_name(forum_url)
      slug = forum_url[%r{/forums/([^/]+?)\.\d+}, 1]
      slug.present? ? slug.tr("-", " ").capitalize : I18n.t("xenforo_mirror.default_category_name")
    end
  end
end
