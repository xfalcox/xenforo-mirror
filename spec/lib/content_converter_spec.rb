# frozen_string_literal: true

RSpec.describe ::XenforoMirror::ContentConverter do
  let(:base_url) { "https://forums.example.com/" }

  def convert(html)
    described_class.to_markdown(html, base_url: base_url)
  end

  it "returns an empty string for blank input" do
    expect(convert(nil)).to eq("")
    expect(convert("")).to eq("")
  end

  it "converts basic formatting to markdown" do
    expect(convert("<b>bold</b> and <i>italic</i>")).to eq("**bold** and *italic*")
  end

  it "rewrites XenForo proxied images back to the origin URL" do
    proxied = "/proxy.php?image=https%3A%2F%2Fcdn.example.com%2Fpic.png&hash=abc&return_error=1"
    md = convert("<img src=\"#{proxied}\" alt=\"pic\" />")
    expect(md).to include("https://cdn.example.com/pic.png")
    expect(md).not_to include("proxy.php")
  end

  it "unwraps link unfurl cards to a bare URL so Discourse oneboxes them" do
    html = <<~HTML
      <div class="bbCodeBlock bbCodeBlock--unfurl js-unfurl" data-url="https://store.steampowered.com/news/app/1/view/2">
        <div class="contentRow"><div class="contentRow-main">Some Title</div></div>
      </div>
    HTML
    md = convert(html)
    expect(md).to include("https://store.steampowered.com/news/app/1/view/2")
    expect(md).not_to include("Some Title")
  end

  it "makes site-relative links and images absolute" do
    md = convert('<a href="/threads/x.5/">link</a>')
    expect(md).to include("https://forums.example.com/threads/x.5/")
  end

  it "strips the 'Click to expand' chrome" do
    html =
      '<blockquote class="bbCodeBlock-content">Quoted text<div class="bbCodeBlock-expand">Click to expand...</div></blockquote>'
    md = convert(html)
    expect(md).to include("Quoted text")
    expect(md).not_to include("Click to expand")
  end
end
