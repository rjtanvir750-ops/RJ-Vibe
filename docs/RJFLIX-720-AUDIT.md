# RJFlix — 720 Feature Audit (v1.8.2)

App renamed (display only) **RJ Video → RJFlix**. Package `com.rjvibe.app` and the
permanent release signing key are unchanged, so v1.8.2 installs over v1.8.1.

Rule applied (from the brief): no fake buttons. A feature is only listed as
present when real code backs it. Duplicates/overlaps in the 720 list are merged
(e.g. 121≈265 "website media detection", 63–71 quality ladder is one quality
picker, 286–300/481–510 AI directory overlap).

## Screenshot fixes in this release (priority)

1. **Home feed empty ("নতুন ভিডিও লোড করা যায়নি")** — root cause: feed/search
   depended solely on `youtube_explode_dart`, which YouTube blocks on some
   networks/IPs. Now: explode first, then the bundled yt-dlp `search`
   bridge (`yt_extract.py: search`, routed in `MainActivity.kt`); `homeFeed()`
   tries several topics and falls back to the cached feed instead of empty.
2. **Sites opening in another browser / X login refused** — root causes:
   (a) AI directory had a prominent "open externally" trailing button →
   replaced with a favourite star; plain tap always opens the in-app browser,
   long-press is the deliberate external gesture. (b) WebView default UA
   carries the `wv` marker that X/Google reject for sign-in → in-app browser
   now sends a plain mobile-Chrome UA (desktop mode still available).

## Added in v1.8.2 (from the 720 list)

- #39/#40/#41/#42, #59 — recent search history with chips + clear (Home search).
- #281/#304 — AI/GitHub favourites (★) with a "Favourites" filter chip.
- #415 — sleep timer in the player (Off → 15 → 30 → 60 min, then pause).
- #63–#71 — already one working quality picker (resume of existing code).
- Display rebrand to RJFlix (label, titles, About).

## Already present before this release (verified in code)

- Home/feed/categories/continue-watching/history (#1–30 mostly; customization
  is category + data-saver, not drag-reorder).
- Search incl. URL/direct-media handling (#31–60 partially: no voice search,
  no duration/date filters yet).
- Streaming via HLS/native player, speeds, skip, captions, PiP/mini player,
  related/up-next, share/save (#61–90 mostly).
- Download manager: queue, pause/resume/cancel/retry, background service,
  notifications, history, trash (#91–120 mostly).
- Website downloader via yt-dlp incl. formats, batch/playlist (#121–150).
- YouTube search/info/related/captions (#151–180).
- Platforms via yt-dlp extractors: YouTube, SoundCloud, Vimeo, Dailymotion,
  Facebook, Instagram, TikTok, X, Reddit, Twitch, direct media, HLS/DASH
  (#181–210, best-effort per site rules).
- Tools screen incl. torrent/magnet handoff, trim/merge/convert (#211–240
  partial; no built-in torrent engine).
- Built-in multi-tab browser, history, bookmarks, incognito, desktop mode
  (#241–270).
- AI directory 100 free sites + 100 GitHub models, search/categories
  (#271–360 as a directory; live GitHub API stats are partial).
- Player: fullscreen, floating/mini, background audio, gestures, external
  orientation controls (#391–420 mostly; no EQ/bass-boost engine).
- Media studio via FFmpeg: trim/merge/convert/compress (#421–450 mostly).
- Status saver + gallery (#541–570).
- Private vault (PIN), recycle bin/trash, restore (#571–630 mostly; no
  biometric/cloud backup yet).
- Settings, in-app update check/download/install (#691–720 mostly).

## Roadmap (not in 1.8.2 — needs new native engine or dependency)

- #43 voice search (speech recognition dependency + permission flow).
- #45–#54 advanced search filters/sorting (needs explode search facets).
- #331–#390 live GitHub API (stars/forks/README/code browsing) — currently a
  curated directory; API integration is the next chunk.
- #451–#480 OCR + translation (ML Kit), #481–#510 is covered as directory.
- #511–#540 full file manager (browsing exists via downloads/vault only).
- #573/#574 biometric unlock (local_auth), #593/#594 backup/restore.
- #631–#660 VPN/Network tools (real VPN needs a VpnService engine — will not
  be faked), speed test.
- #661–#690 light theme (UI is dark-hardcoded), font scaling.
- #211–#240 built-in torrent engine.

Nothing above is shown as a working button until its code exists.
