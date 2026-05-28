# frozen_string_literal: true

RSpec.describe ::XenforoMirror::CategorySeeder do
  let(:forum_url) { "https://forums.example.com/forums/changelog.10/" }

  describe ".node_id_from_url" do
    it "extracts the node id from a forum URL" do
      expect(described_class.node_id_from_url(forum_url)).to eq("10")
      expect(described_class.node_id_from_url("https://x.test/forums/bug-reports.6/")).to eq("6")
      expect(described_class.node_id_from_url("https://x.test/about")).to be_nil
    end
  end

  describe ".ensure!" do
    it "creates a category keyed on the node id, with a name and permalink" do
      expect { described_class.ensure!(forum_url, name: "Changelog") }.to change {
        Category.count
      }.by(1)

      category = ::XenforoMirror::Lookup.category_for_node(10)
      expect(category).to be_present
      expect(category.name).to eq("Changelog")
      expect(category.custom_fields["xf_node_id"]).to eq(10)
      expect(Permalink.find_by(url: "forums/changelog.10")&.category_id).to eq(category.id)
    end

    it "is idempotent for the same node id" do
      first = described_class.ensure!(forum_url, name: "Changelog")
      second = described_class.ensure!(forum_url, name: "Changelog again")
      expect(second).to eq(first)
      expect(Category.where(id: first.id).count).to eq(1)
    end

    it "derives a name from the slug when none is given" do
      category = described_class.ensure!("https://x.test/forums/bug-reports.6/")
      expect(category.name).to eq("Bug reports")
    end

    it "returns nil when the URL has no node id" do
      expect(described_class.ensure!("https://x.test/whatever")).to be_nil
    end
  end
end
