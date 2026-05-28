# frozen_string_literal: true

module ::XenforoMirror
  # Finds or creates the staged Discourse user that mirrors a XenForo author.
  # Keyed on the XenForo user id (stable across username changes); falls back to
  # the username when the id is unavailable (e.g. a deleted account).
  module UserImporter
    module_function

    def find_or_create(username:, user_id:)
      return Discourse.system_user if username.blank? && user_id.blank?

      existing = Lookup.user_for_xf_id(user_id) || Lookup.user_for_xf_username(username)
      return existing if existing

      DistributedMutex.synchronize(
        "xenforo_mirror:user:#{user_id || username}",
        validity: 5.minutes,
      ) do
        Lookup.user_for_xf_id(user_id) || Lookup.user_for_xf_username(username) ||
          create_staged(username, user_id)
      end
    end

    def create_staged(username, user_id)
      name = username.presence || "xf-user-#{user_id}"
      email = "xf-#{user_id.presence || name.parameterize}@xenforo.invalid"

      User.create!(
        email: email,
        username: UserNameSuggester.suggest(name),
        name: name,
        staged: true,
        approved: true,
        trust_level: TrustLevel[0],
        custom_fields: { "xf_username" => username, "xf_user_id" => user_id }.compact,
      )
    end
  end
end
