# XenForo Mirror

Mirrors selected categories of a public XenForo forum into Discourse as **flat
topics** (the Discourse default — no nested replies), kept loosely in sync. Built
to seed demo sites with real, evergreen content from an upstream community.

It scrapes the source forum's **public HTML/RSS** — no database access and no
XenForo API key required.

## How it works

A single scheduled job, `Jobs::XenForoMirror::PollForums`, runs every 5 minutes.
For each forum URL in `xenforo_mirror_forum_urls` it:

1. Reads the forum node's RSS feed (`<forum_url>/index.rss`) — the cheapest,
   most robust source for the category's most recent threads. There is **no deep
   backfill**: the feed's recent threads are exactly the evergreen content we want.
2. Ensures a Discourse category exists for that forum node (keyed on the XenForo
   `node_id` parsed from the URL, e.g. `changelog.10` → node `10`), naming it from
   the feed's channel title.
3. Enqueues `Jobs::XenForoMirror::ImportThread` for any thread that is new, or
   whose RSS `pubDate` (last-activity time) is newer than what we last synced.

`ImportThread` delegates to `XenForoMirror::ThreadImporter`, which scrapes the
full thread (across all pages) and upserts it:

- The **thread starter** becomes the topic's first post.
- Every **later post** becomes a flat reply.
- Posts are matched by `xf_post_id` and skipped if already imported, so the same
  job performs both the initial import and the appending of newly seen replies.
- Authors become **staged users**, keyed on `xf_user_id` (stable across username
  changes), with the XenForo handle preserved on a custom field.
- Rendered post HTML (`.bbWrapper`) is converted to Markdown by core's
  `HtmlToMarkdown`, after normalising XenForo specifics: link/media unfurl cards
  become bare URLs (so Discourse oneboxes them), `/proxy.php` images are rewritten
  to their origin URL, and site-relative links/images are made absolute.

`Permalink`s are created for both categories (`forums/<slug>.<node_id>`) and
topics (`threads/<thread_id>`) so links from the source forum resolve.

## Settings

- `xenforo_mirror_enabled` — master switch. Flipping it on triggers an immediate poll.
- `xenforo_mirror_base_url` — base URL of the source forum (resolves relative links/images).
- `xenforo_mirror_forum_urls` — list of forum-category URLs to mirror; each becomes a category.
- `xenforo_mirror_max_threads_per_forum` — recent threads tracked per forum per poll (default 30).
- `xenforo_mirror_request_delay_ms` — politeness delay between HTTP requests (default 500ms).

## Custom fields

- topic: `xf_thread_id` (int), `xf_sync_state` (json)
- post: `xf_post_id` (int)
- user: `xf_username` (string), `xf_user_id` (int)
- category: `xf_node_id` (int)

## Politeness

This plugin scrapes a third-party public site. It identifies itself with a
descriptive User-Agent, throttles requests via `xenforo_mirror_request_delay_ms`,
caps tracked threads per poll, and only re-fetches a thread when its feed activity
timestamp advances.

## Attribution

Mirrored content (including author handles) is republished onto the demo site.
Demo sites carry a pinned topic explaining that the site is a mirror and pointing
visitors to the source forum to participate; this plugin does not create that
topic.

## Known limitations / follow-ups

- **No edit re-sync (v1).** Edits to already-imported posts are not pulled; only
  new replies are appended. (`ThreadImporter` is structured so revising existing
  posts could be added later.)
- **Re-sync re-fetches all pages** of a changed thread; fine for low-volume
  demos, but a "last page only" fast path could be added for busy threads.
- **Deletions upstream are not propagated.**
