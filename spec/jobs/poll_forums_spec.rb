# frozen_string_literal: true

RSpec.describe ::Jobs::XenforoMirror::PollForums do
  let(:forum_url) { "https://forums.example.com/forums/changelog.10/" }

  before do
    SiteSetting.xenforo_mirror_enabled = true
    SiteSetting.xenforo_mirror_forum_urls = forum_url
  end

  def feed_with(refs)
    ::XenforoMirror::ForumFeed::Feed.new(title: "Changelog", threads: refs)
  end

  def ref(thread_id, posted_at)
    ::XenforoMirror::ForumFeed::ThreadRef.new(
      thread_id: thread_id,
      url: "https://forums.example.com/threads/t.#{thread_id}/",
      title: "Thread #{thread_id}",
      author: "Yoshi",
      posted_at: posted_at,
    )
  end

  it "does nothing when disabled" do
    SiteSetting.xenforo_mirror_enabled = false
    allow(::XenforoMirror::ForumFeed).to receive(:fetch)
    described_class.new.execute({})
    expect(::XenforoMirror::ForumFeed).not_to have_received(:fetch)
  end

  it "seeds the category and enqueues an import for each new thread" do
    allow(::XenforoMirror::ForumFeed).to receive(:fetch).and_return(
      feed_with([ref(135_477, Time.utc(2026, 5, 28))]),
    )

    expect_enqueued_with(
      job: ::Jobs::XenforoMirror::ImportThread,
      args: {
        thread_id: 135_477,
        thread_url: "https://forums.example.com/threads/t.135477/",
        forum_url: forum_url,
        fallback_title: "Thread 135477",
        last_activity: Time.utc(2026, 5, 28).to_i,
      },
    ) { described_class.new.execute({}) }

    expect(::XenforoMirror::Lookup.category_for_node(10)).to be_present
  end

  it "skips threads already imported with no newer activity" do
    last = Time.utc(2026, 5, 28)
    described_class.new # ensure constants loaded
    ::XenforoMirror::CategorySeeder.ensure!(forum_url, name: "Changelog")
    topic = Fabricate(:topic)
    topic.upsert_custom_fields(
      "xf_thread_id" => "135477",
      "xf_sync_state" => { "last_activity" => last.to_i }.to_json,
    )

    allow(::XenforoMirror::ForumFeed).to receive(:fetch).and_return(feed_with([ref(135_477, last)]))

    expect_not_enqueued_with(job: ::Jobs::XenforoMirror::ImportThread) do
      described_class.new.execute({})
    end
  end

  it "re-enqueues an imported thread when the feed shows newer activity" do
    ::XenforoMirror::CategorySeeder.ensure!(forum_url, name: "Changelog")
    topic = Fabricate(:topic)
    topic.upsert_custom_fields(
      "xf_thread_id" => "135477",
      "xf_sync_state" => { "last_activity" => Time.utc(2026, 5, 1).to_i }.to_json,
    )

    allow(::XenforoMirror::ForumFeed).to receive(:fetch).and_return(
      feed_with([ref(135_477, Time.utc(2026, 5, 28))]),
    )

    expect_enqueued_with(job: ::Jobs::XenforoMirror::ImportThread, args: { thread_id: 135_477 }) do
      described_class.new.execute({})
    end
  end
end
