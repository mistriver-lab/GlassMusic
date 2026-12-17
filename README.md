# GlassMusic — Apple Music-style iOS player (iOS 26+ / Swift 6)

> **`v0.4.0-beta.1`** — 个人侧载版，不上架 App Store。目标是 1:1 还原 Apple Music（iOS 26）界面，音乐来源换成 Spotify + 免费音源。

## v0.4.0 更新（2026-12-17）

- 真搜索：未登录时搜“稻香 周杰伦”走 Piped 打分搜索（Spotube 打分表：标题/上传者/时长），结果带匹配度徽章，点开直接播真音频（AAC itag 140）。
- 解析链：Piped 取流 → YouTube → NetEase；播不动时显示具体原因，不再只说“所有音源都失败了”；设置页新增「真实音源诊断」。
- 实测状态（2026-12-17）：Piped 搜索可用，但取流当天被 YouTube 要求验证，真机能否播出以实测为准，见 STATE.md。

## v0.3.0 更新（2026-12-17）

- 底部 5 个标签按 Apple Music 排：首页（听 Now）、浏览、我的音乐（资料库）、搜索、设置。
- 我的音乐：本地歌单（新建/重命名/删除/加歌）、艺人、专辑、歌曲、喜欢的歌曲、已下载，全部不登录也能用，存在本地。
- 播放器加功能（版式不变）：爱心喜欢、“…”菜单（喜欢/加入歌单/分享/下载/睡眠定时/黑名单）、队列左滑删歌、睡眠定时到点暂停。
- 下载离线：下载后优先播本地文件，离线也能播；已下载列表带大小、可删除。
- 演示曲目 3 → 9 首（SoundHelix Song 1–9，全部核过能访问）。
- 搜索分四类：歌曲 / 专辑 / 艺人 / 歌单；结果长按可喜欢、加歌单、下载、拉黑。
- 最近播放（最近 20 首）、黑名单（单曲/艺人，自动切歌跳过）、设置页显示当前音源。
- Spotify 登录仍需自己填 Client ID：首页和设置页写了三步中文说明，不填也能用上面全部功能。

## v0.2.0 更新（2026-12-17）

- 新增 App 图标：红粉渐变 + 白色音符（`AppIcon-1024.png`），之前是空的。
- 全面中文化：首页 / 搜索 / 设置、播放器、歌词、报错全部简体中文。
- 全屏播放器按 Apple Music iOS 26 重排：顶栏不遮状态栏、封面宽 = 屏幕宽 − 48、标题左对齐、进度条左侧已播 / 右侧剩余时间（带减号）、控制键全白、激活态粉色、音量条 + AirPlay + 播放列表。
- 修了演示曲目 0:00 / 0:00 的 bug：演示曲目写了 ffprobe 实测时长，播放器还会从 AVAsset 读真实时长。

GlassMusic borrows Spotube's hybrid idea — **Spotify for metadata &
recommendations, free sources for audio, LRCLIB for synced lyrics** — but
implements it natively in SwiftUI / AVPlayer, with the bugs Spotube v6.2.0
hit on iPhone deliberately designed out (see "Lessons from Spotube" below).

## What it does

- **Home**: Demo tracks (play with no login — 9 SoundHelix tracks now),
  Made For You playlists (Discover Weekly / Daily Mix / Release Radar),
  Liked Songs from your Spotify account, Recently Played, Hot Playlists.
- **Browse**: Hot playlists and genre categories (tap a genre to search it
  via the free audio source, no login needed).
- **My Music (Library)**: local playlists (create / rename / delete /
  add tracks), artists, albums, songs, liked songs, downloads — all
  persisted locally, no login needed.
- **Search**: four filters — songs / albums / artists / playlists.
  Spotify search when signed in, free-source (Piped) search when not.
  Long-press any result to like it, add it to a playlist, download it
  or blacklist it.
- **Player**: Apple Music-style mini-player → full player with
  matched-geometry zoom transition, blurred album-art background, scrubber,
  shuffle / repeat, queue list (swipe to delete), sleep timer, like button
  and a "..." menu (like / add to playlist / share / download / sleep
  timer / blacklist), background audio + lock-screen controls.
- **Downloads**: download the resolved audio file; downloaded tracks play
  from local storage first, offline, and are listed with size in My Music.
- **Lyrics**: LRCLIB synced LRC, current line highlighted + centered,
  tap a line to seek, ±0.5s sync offset adjustment (Settings).
- **Audio chain** (in order): demo direct URL → **Piped** → **YouTube
  InnerTube** → **NetEase**. All requests go through the system proxy
  (URLSession default) — in China that means your Loon proxy; nothing
  hard-codes a direct IP.

## Set up Spotify (optional — Demo mode works without it)

1. Create an app at <https://developer.spotify.com/dashboard>.
2. Add redirect URI `glassmusic://spotify-callback` to that app.
3. Open `Sources/Services/SpotifyService.swift` and paste your Client ID
   into `SpotifyConfig.clientID` (replace `"YOUR_SPOTIFY_CLIENT_ID"`).
   The Client ID is a **public identifier, not a secret** — but never put a
   client secret or any password in this project.
4. In the app: Settings → Connect Spotify → sign in in Safari → the app
   reopens and loads your library.

> Why no `/v1/recommendations` call? Spotify deprecated that endpoint on
> 2024-11-27 for apps created after that date (new apps get 403). This app
> instead reads the recommendation playlists Spotify already generates for
> you (Discover Weekly / Daily Mix / Release Radar).

## How CI builds the IPA

Same workflow as GlassMPV, minus FFmpegKit:

1. Push to `main` → GitHub Actions (`macos-latest`) runs:
   `xcodegen generate` → simulator XCTest → unsigned Release build.
2. The unsigned IPA is uploaded as the `GlassMusic-unsigned-ipa`
   artifact (30-day retention), named
   `GlassMusic-<VERSION>-b<BUILD>-unsigned.ipa`.
3. No SPM dependencies at all, so there is nothing to resolve or cache —
   CI is just XcodeGen + xcodebuild.

Local preflight (no Xcode needed):

```sh
python3 scripts/glassmusic_preflight.py
```

## Install on iPhone (unsigned IPA)

1. Download the `GlassMusic-unsigned-ipa` artifact from the Actions run.
2. Sign + install with **TrollStore**, **AltStore**, **Sideloadly** or
   **SideStore** (same flow as GlassMPV).
3. Requires **iOS 26.0+**. A free Apple ID signature lasts 7 days and
   needs re-signing, same as any sideloaded app.

## Lessons from Spotube v6.2.0 (why this app is built this way)

- **Null biography crash**: Spotube's Kotlin parser threw
  `JsonDecodingException` at `$.data.artistUnion.profile.biography.text`
  because Spotify returned `text: null`. Every Codable model here uses
  `decodeIfPresent` / Optional fields with defaults, and XCTest proves a
  Spotify payload full of nulls parses without crashing.
- **Stuck at 00:00**: AVPlayer cannot play Opus/WebM, which is what
  Piped/YouTube return first. This app explicitly picks MP4/M4A (AAC)
  audio streams; if only Opus exists it falls through to the next source
  instead of handing AVPlayer an unplayable URL.
- **Silent failures**: a failed audio source shows an error message in
  the player instead of a frozen progress bar, and the next source in
  the chain is tried automatically.

## Known limits

- Not on the App Store and never will be in this form (unofficial audio
  sources + Spotify metadata reuse). Personal use / sideload only.
- Piped instances die and YouTube changes its InnerTube responses; the
  fallback chain exists for exactly that reason, but any single source
  can break until updated.
- Spotify login needs a Spotify Developer Client ID (see above).
- Lyrics depend on LRCLIB coverage; Chinese indie tracks may only have
  plain (unsynced) lyrics or none at all.
- Tokens are stored in UserDefaults for this beta — move them to Keychain
  before any wider distribution (marked TODO in `SpotifyService`).
