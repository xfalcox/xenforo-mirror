# frozen_string_literal: true

RSpec.describe ::XenforoMirror::UserImporter do
  describe ".find_or_create" do
    it "creates a staged user preserving the XenForo username and id" do
      expect { described_class.find_or_create(username: "Yoshi", user_id: 1) }.to change {
        User.count
      }.by(1)

      user = ::XenforoMirror::Lookup.user_for_xf_id(1)
      expect(user).to be_present
      expect(user).to be_staged
      expect(user.email).to eq("xf-1@xenforo.invalid")
      expect(user.custom_fields["xf_username"]).to eq("Yoshi")
      expect(user.custom_fields["xf_user_id"]).to eq(1)
    end

    it "is idempotent on the XenForo user id even if the username changes" do
      first = described_class.find_or_create(username: "Yoshi", user_id: 1)
      second = described_class.find_or_create(username: "YoshiRenamed", user_id: 1)
      expect(second).to eq(first)
    end

    it "falls back to username lookup when no user id is available" do
      first = described_class.find_or_create(username: "Guest", user_id: nil)
      second = described_class.find_or_create(username: "Guest", user_id: nil)
      expect(second).to eq(first)
    end

    it "handles usernames that collide with existing Discourse usernames" do
      Fabricate(:user, username: "Yoshi")
      imported = described_class.find_or_create(username: "Yoshi", user_id: 7)
      expect(imported.username).not_to eq("Yoshi")
      expect(imported.custom_fields["xf_username"]).to eq("Yoshi")
    end

    it "returns the system user when there is no author at all" do
      expect(described_class.find_or_create(username: nil, user_id: nil)).to eq(
        Discourse.system_user,
      )
    end
  end
end
