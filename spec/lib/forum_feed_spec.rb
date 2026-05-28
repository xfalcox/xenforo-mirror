# frozen_string_literal: true

RSpec.describe ::XenforoMirror::ForumFeed do
  let(:rss) { File.read(File.expand_path("../fixtures/forum_feed.rss", __dir__)) }

  describe ".parse" do
    it "extracts the channel title and thread refs" do
      feed = described_class.parse(rss)

      expect(feed.title).to eq("Changelog")
      expect(feed.threads.size).to eq(2)

      first = feed.threads.first
      expect(first.thread_id).to eq(135_477)
      expect(first.url).to eq("https://forums.example.com/threads/05-22-2026-update.135477/")
      expect(first.title).to eq("05-22-2026 Update")
      expect(first.author).to eq("Yoshi")
      expect(first.posted_at).to eq_time(Time.utc(2026, 5, 28, 17, 15, 29))
    end

    it "falls back to the thread id in the URL when guid is not numeric" do
      xml =
        rss.sub(
          "<guid isPermaLink=\"false\">135477</guid>",
          "<guid isPermaLink=\"true\">https://forums.example.com/threads/05-22-2026-update.135477/</guid>",
        )
      feed = described_class.parse(xml)
      expect(feed.threads.first.thread_id).to eq(135_477)
    end
  end

  describe ".feed_url_for" do
    it "appends index.rss without doubling the slash" do
      expect(described_class.feed_url_for("https://x.test/forums/changelog.10/")).to eq(
        "https://x.test/forums/changelog.10/index.rss",
      )
      expect(described_class.feed_url_for("https://x.test/forums/changelog.10")).to eq(
        "https://x.test/forums/changelog.10/index.rss",
      )
    end
  end

  describe ".fetch" do
    it "fetches the feed URL through the http client and parses it" do
      http = instance_double(::XenforoMirror::HttpClient)
      feed_url = "https://forums.example.com/forums/changelog.10/index.rss"
      allow(http).to receive(:get).with(feed_url).and_return(rss)

      feed =
        described_class.fetch("https://forums.example.com/forums/changelog.10/", http: http)

      expect(http).to have_received(:get).with(feed_url)
      expect(feed.threads.size).to eq(2)
    end

    it "returns nil when the fetch fails" do
      http = instance_double(::XenforoMirror::HttpClient, get: nil)
      expect(described_class.fetch("https://x.test/forums/c.1/", http: http)).to be_nil
    end
  end
end
