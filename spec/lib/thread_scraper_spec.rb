# frozen_string_literal: true

RSpec.describe ::XenforoMirror::ThreadScraper do
  let(:html) { File.read(File.expand_path("../fixtures/thread.html", __dir__)) }
  let(:url) { "https://forums.example.com/threads/05-22-2026-update.135477/" }

  it "parses the title and ordered posts from a single-page thread" do
    http = instance_double(::XenforoMirror::HttpClient)
    allow(http).to receive(:get).with(url).and_return(html)

    data = described_class.new(http: http).scrape(url)

    expect(http).to have_received(:get).with(url)
    expect(data.thread_id).to eq(135_477)
    expect(data.title).to eq("05-22-2026 Update")
    expect(data.posts.size).to eq(2)

    op = data.posts.first
    expect(op.post_id).to eq(256_706)
    expect(op.author).to eq("Yoshi")
    expect(op.user_id).to eq(1)
    expect(op.posted_at).to eq_time(Time.parse("2026-05-22T17:11:11-0700"))
    expect(op.html).to include("Patch notes for today.")

    reply = data.posts.last
    expect(reply.post_id).to eq(256_800)
    expect(reply.author).to eq("Reactor")
    expect(reply.user_id).to eq(42)
  end

  it "derives the thread id from the URL when not supplied" do
    http = instance_double(::XenforoMirror::HttpClient, get: html)
    data = described_class.new(http: http).scrape(url)
    expect(data.thread_id).to eq(135_477)
  end

  it "returns nil when the first page cannot be fetched" do
    http = instance_double(::XenforoMirror::HttpClient, get: nil)
    expect(described_class.new(http: http).scrape(url)).to be_nil
  end

  it "follows pagination and concatenates posts from later pages" do
    page2 =
      html
        .gsub("256706", "256900")
        .gsub("256800", "256901")
        .sub(
          "<div class=\"block-body js-replyNewMessageContainer\">",
          "<div class=\"block-body\"><nav class=\"pageNav-main\"></nav>",
        )
    paged_first =
      html.sub(
        "<div class=\"block-body js-replyNewMessageContainer\">",
        "<nav class=\"pageNav-main\"><ul><li class=\"pageNav-page\"><a href=\"#\">1</a></li><li class=\"pageNav-page\"><a href=\"#\">2</a></li></ul></nav><div class=\"block-body js-replyNewMessageContainer\">",
      )

    http = instance_double(::XenforoMirror::HttpClient)
    allow(http).to receive(:get).with(url).and_return(paged_first)
    allow(http).to receive(:get).with("#{url.chomp("/")}/page-2").and_return(page2)

    data = described_class.new(http: http).scrape(url)
    expect(data.posts.map(&:post_id)).to contain_exactly(256_706, 256_800, 256_900, 256_901)
  end
end
