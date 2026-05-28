# frozen_string_literal: true

RSpec.describe ::XenforoMirror::ThreadImporter do
  let(:thread_id) { 135_477 }
  let(:thread_url) { "https://forums.example.com/threads/05-22-2026-update.135477/" }
  let(:forum_url) { "https://forums.example.com/forums/changelog.10/" }

  def post(post_id:, author:, user_id:, html:, at: Time.utc(2026, 5, 22, 17))
    ::XenforoMirror::ThreadScraper::Post.new(
      post_id: post_id,
      author: author,
      user_id: user_id,
      posted_at: at,
      html: html,
    )
  end

  def importer_for(posts, title: "05-22-2026 Update")
    scraper = instance_double(::XenforoMirror::ThreadScraper)
    data =
      ::XenforoMirror::ThreadScraper::ThreadData.new(
        thread_id: thread_id,
        title: title,
        posts: posts,
      )
    allow(scraper).to receive(:scrape).with(thread_url, thread_id: thread_id).and_return(data)
    described_class.new(
      thread_id: thread_id,
      thread_url: thread_url,
      forum_url: forum_url,
      scraper: scraper,
    )
  end

  it "creates a topic from the OP and flat replies, in the mirrored category" do
    posts = [
      post(post_id: 256_706, author: "Yoshi", user_id: 1, html: "Patch notes for today."),
      post(post_id: 256_800, author: "Reactor", user_id: 42, html: "Thanks for the update!"),
    ]

    topic_post = importer_for(posts).import!
    topic = topic_post.topic

    expect(topic.title).to eq("05-22-2026 Update")
    expect(topic.category).to eq(::XenforoMirror::Lookup.category_for_node(10))
    expect(topic.custom_fields["xf_thread_id"]).to eq(thread_id)
    expect(topic.posts.order(:post_number).count).to eq(2)

    op = topic.first_post
    expect(op.raw).to eq("Patch notes for today.")
    expect(op.custom_fields["xf_post_id"]).to eq(256_706)
    expect(op.user.custom_fields["xf_user_id"]).to eq(1)

    reply = topic.posts.order(:post_number).last
    expect(reply.raw).to eq("Thanks for the update!")
    expect(reply.custom_fields["xf_post_id"]).to eq(256_800)

    expect(Permalink.find_by(url: "threads/#{thread_id}")&.topic_id).to eq(topic.id)
  end

  it "is idempotent and only appends newly seen replies on re-sync" do
    posts = [post(post_id: 256_706, author: "Yoshi", user_id: 1, html: "Patch notes.")]
    topic_post = importer_for(posts).import!
    topic = topic_post.topic
    expect(topic.posts.count).to eq(1)

    # Re-run with an additional reply present in the thread.
    posts_with_reply =
      posts + [post(post_id: 256_800, author: "Reactor", user_id: 42, html: "Nice!")]

    expect { importer_for(posts_with_reply).import! }.to change { topic.reload.posts.count }.by(1)
    expect { importer_for(posts_with_reply).import! }.not_to change { topic.reload.posts.count }
  end

  it "records sync state on the topic" do
    posts = [post(post_id: 256_706, author: "Yoshi", user_id: 1, html: "Patch notes.")]
    importer =
      described_class.new(
        thread_id: thread_id,
        thread_url: thread_url,
        forum_url: forum_url,
        last_activity: 1_700_000_000,
        scraper:
          instance_double(::XenforoMirror::ThreadScraper).tap do |s|
            allow(s).to receive(:scrape).and_return(
              ::XenforoMirror::ThreadScraper::ThreadData.new(
                thread_id: thread_id,
                title: "T",
                posts: posts,
              ),
            )
          end,
      )
    topic_post = importer.import!
    state = JSON.parse(topic_post.topic.custom_fields["xf_sync_state"])
    expect(state["last_activity"]).to eq(1_700_000_000)
    expect(state["last_synced_at"]).to be_present
  end
end
