# GlassMusic — project state

## Metadata
- **Project**: `GlassMusic` — Apple Music-style iOS music player
- **Path on Gongban**: `C:\Users\21920\Desktop\GlassMusic`
- **Repo**: `mistriver-lab/GlassMusic` (private)
- **Version**: `0.3.0-beta.1` (see `VERSION`)
- **Stack**: Swift 6.0 / iOS 26+ / XcodeGen, ZERO external SPM dependencies
  (only AVFoundation / AVPlayer + URLSession + SwiftUI + MediaPlayer)
- **Sibling reference project**: `C:\Users\21920\Desktop\ipa开发`
  (GlassMPV, `mistriver-lab/GlassMPV` + `GlassMPV-Public`) — workflow
  mirrored from it, GlassMPV itself untouched.

## Current stage — v0.4.0-beta.1 (2026-12-17)
用户说 v0.3 “就是做了个壳子空中楼阁”，要求看 Spotube 的实现、做真功能。
按 Spotube 研究（`~/workspace/spotube-study/`，v6.2.0 Kotlin 重写）移植了
它的匹配算法与音源架构，不抄代码。

### v0.4.0 改了什么
- **新增 `RealAudioService.swift`**：Piped 动态实例发现（按验证排序的
  实例列表，运行时逐个试，第一个返回 200 的胜出，不再写死单个实例），
  Spotube 打分表原样移植（标题 +0.3、上传者是艺人 +0.3、时长差 ≤10s
  +0.2 / ≤30s +0.1、标题含艺人 +0.1、标题含专辑 +0.1、"Artist - Topic"
  +0.1，≥0.3 保留、≥0.6 算稳），搜索顺序 "歌名 艺人" → 歌名。
  查询解析："稻香 周杰伦" 拆成歌名 + 艺人。
- **解析链**：已带 videoID 的歌直接走 Piped `/streams/{id}` 取流；
  Spotify 的歌先做一次打分搜索再解析，不再取第一个结果；只取 AAC
  （itag 140 优先，否则最高码率 audio/mp4），Opus/WebM 永不交给 AVPlayer。
  Piped `/streams` 返回 `{"error": ...}` 时记录原文并换下一个实例。
- **搜索页**：未登录时走打分搜索，结果行带「匹配 92%」徽章（≥60% 绿，
  否则橙），底部栏显示实际用到的 Piped 实例；搜不到时显示具体错误。
- **播放失败不再只说“所有音源都失败了”**：`AudioPlayerManager` 把
  `RealAudioService.lastResolveError` 原文显示出来（例如 YouTube 的
  bot 验证错误）。
- **设置页新增「真实音源诊断」**：当前 Piped 实例 + 上次解析失败原文。
- **测试**：打分表 3 个（满分≥0.6、错歌<0.3、时长分）、查询解析、
  itag 140 优先、Piped 错误体空容忍。共 12 → 18 个测试。
- **版本**：VERSION `0.4.0-beta.1`，project.yml MARKETING_VERSION `0.4.0`。

### v0.4.0 验证实录（2026-12-17，本 VM curl，勿夸大）
- ✅ Piped 搜索可用：`api.piped.private.coffee`、`pipedapi.ducks.party`
  返回 200，"稻香" 20 条结果，标题/时长正确；其余 13 个公开实例
  全死（521 / 410 Gone / 502 / 连不上 / 已关停）。
- ❌ Piped `/streams` 当天不可用：周杰伦的视频（`l6a5D6yxqEU`、
  `sHD_z90ZKV0`）返回 `SignInConfirmNotBotException`（YouTube 要求
  "Sign in to confirm that you're not a bot"，LOGIN_REQUIRED）；其他
  视频返回空 `audioStreams`。两个可用实例都一样，不是单个实例问题。
- ❌ Invidious 死（403 / endpoint disabled）；InnerTube `/v1/player`
  本 VM 返回空；YouTube 观看页 `ytInitialPlayerResponse` 虽有 16 个
  adaptiveFormats 但已无 `url` 字段（SABR 时代，只有
  `serverAbrStreamingUrl`），纯 Swift 直取流走不通。
- ✅ yt-dlp（VM 内 venv，2026.12.12）能取到稻香 itag 140（AAC 130k，
  googlevideo.com，HEAD 跟随 200 audio/mp4，Range GET 206，前 2KB
  为 `ftypdash iso6mp41`）——证明音频本身存在且 AVPlayer 可播，
  但 yt-dlp 是 Python 程序，无法在 iOS 上跑。
- ❌ 酷狗搜索可用但取播放地址失败（`url` 为空，trackercdn
  errcode 20028）；QQ 搜索返回 0 条；网易云搜索返回加密串未解。
- **结论**：v0.4 把“真搜索 + 真打分 + 真 AAC 解析链”都做进了 App，
  但真歌能否在真机上播出，取决于 Piped 实例当天是否被 YouTube 封。
  必须在用户 iPhone 上实测搜“稻香”并点播，看到出声才算数——
  在此之前不要对外声称“已验证可播”。

## Current stage — v0.3.0-beta.1 (2026-12-17, 本地未推)
用户反馈 v0.2.0“功能严重缺失，全部都缺”，定稿口径：**Spotube 只做资源/
模式参考（Spotify 数据 + 免费音源那套架构），排版和功能一律对标
Apple Music iOS 26**。本版按 Spotube 的功能清单（以 team-spotube/spotube
仓库 README 与 v3.0.0 / v6.0.0-beta.0 更新日志为准，不抄代码、只对功能）
把缺的功能补齐，入口和排版全部放在 Apple Music 对应的位置上。

### 参考的 Spotube 功能来源
- 仓库：https://github.com/team-spotube/spotube （v6，AGPL-3.0，Compose
  Multiplatform 重写；原 KRTirtho/spotube 已迁移到 team-spotube）
- README 功能：插件化音源、免费下载（带标签的元数据）、同步歌词、
  跨平台、无遥测、本地播放控制。
- v3.0.0 更新日志：Piped 音源支持、睡眠定时、播放队列、本地曲目、
  黑名单（track_tile blacklisted 状态）、歌单/专辑页、YouTube + Piped
  双音源、搜索替代音源。
- v6.0.0-beta.0 更新日志：黑名单（曲目和艺人）、艺人总览（专辑/相关
  艺人/精选歌单）、歌单创建与编辑、音频缓存、资料库（播放列表/专辑/
  艺人/本地曲目/下载）、搜索分类。

### v0.3.0 改了什么
- **底部标签按 Apple Music 排（5 个）**：首页（听 Now：问候、最近播放、
  为你推荐、热门歌单）、浏览（热门歌单入口 + 分类网格）、我的音乐
  （资料库）、搜索、设置。
- **我的音乐**（`LibraryView`，Apple Music 资料库分组列表）：
  播放列表（新建/重命名/删除/加歌/移歌）、艺人、专辑、歌曲、
  喜欢的歌曲、已下载；全部本地持久化（`LibraryStore`，Documents 下
  JSON，无 SwiftData、无新依赖），不登录也能用。
- **播放器功能**（版式不变，只加功能）：标题旁爱心（喜欢/取消喜欢），
  "…" 菜单 = 喜欢、加入歌单（含新建歌单）、分享、下载/删除下载、
  睡眠定时（关闭/15/30/60 分钟，菜单里显示剩余时间）、加入黑名单；
  播放队列左滑删歌；睡眠定时到点暂停（`AudioPlayerManager`）。
- **下载 / 离线**（`DownloadManager`）：下载解析到的音频到
  Documents/Downloads，播放时优先播本地文件，离线也能播；已下载列表
  显示大小、可删除；不支持下载的歌明确提示“这首歌暂不支持下载”。
- **更多歌**：演示曲目 3 → 9 首（SoundHelix Song 1–9，curl -I 逐个核过
  全部 200；Song 3–8 未实测时长，留空，播放器从 AVAsset 兜底）。
- **搜索分类**：歌曲 / 专辑 / 艺人 / 歌单四档；登录后走 Spotify
  searchAll 一次返回四类，专辑/艺人/歌单点开可看曲目；没登录走
  Piped 搜歌，专辑/艺人从结果归类，歌单搜本地歌单；结果行长按可
  喜欢、加歌单、下载、拉黑。
- **最近播放**：最近 20 首，持久化，首页横滑卡片 + 可清空；播放回调
  由 ContentView 接进 `AudioPlayerManager.onTrackStarted`。
- **黑名单**（Spotube 有）：拉黑单曲或整个艺人，自动切歌时跳过，
  设置页可管理移出。
- **音源显示**（设置页）：播放顺序 Piped → YouTube → NetEase，当前这首
  在用哪个音源（演示直链 / Piped / YouTube / NetEase / 本地已下载）。
- **Spotify 登录**：流程没变（没 Client ID 没法假装能登），首页和设置
  页改成三步中文说明：Spotify for Developers 建 App → 回调填
  `glassmusic://spotify-callback` → Client ID 填进 SpotifyConfig.clientID
  重编。以上全部功能不登录都能用。
- **版本**：VERSION `0.3.0-beta.1`，project.yml MARKETING_VERSION `0.3.0`，
  preflight 期望版本同步改为 `0.3.0-beta.1`，期望类型新增 LibraryStore /
  LocalPlaylist / DownloadManager / DownloadedTrack / LibraryView /
  BrowseView / TrackMenuButtons / AddToPlaylistSheet /
  SpotifySearchAllResponse；测试里演示曲目数量断言由 3 改为 9。

### 没做的 Spotube 功能（及原因）
- **播客 / Shows**：Spotube 明确不支持（音频只在 Spotify 有，需
  Premium），我们也不做。
- **Jam / 一起听、Spotube Connect、Scrobbling**：多人/账号联动功能，
  单机侧载版没必要，不做。
- **插件系统**：Spotube v6 的插件化架构太大，不做；音源固定
  Piped → YouTube → NetEase 三档。
- **本地音乐文件导入**：Spotube 有本地曲目库；iOS 沙盒读不到用户
  音乐文件，不做，已下载的歌就是本地库。
- **无尽播放（播完自动推荐）**：Spotube v6 有；需要推荐接口，
  本版不做，队列播完即停。
- **歌词插件 / 端到端歌词缓存**：已有 LRCLIB 同步歌词，够用。

## Current stage — v0.2.0-beta.1 (2026-12-17)
Apple Music iOS 26 1:1 还原版，音乐来源仍是 Spotify + Piped / YouTube /
NetEase，界面全部简体中文。用户 2026-12-17 反馈 v0.1.0 的 IPA：没图标、
没中文、播放界面不对、根本不像 Apple Music——本版逐项改掉。

### v0.2.0 改了什么
- **App 图标**：`Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`
  （1024×1024，红粉渐变 + 白色音符，PIL 绘制），Contents.json 已引用。
  之前 AppIcon 为空（`images: []`），是 CI 打包 Assets.car 缺失的根因之一。
- **全屏播放器**（`FullPlayerView`，Apple Music iOS 26 版式）：
  顶栏用 GeometryReader 的 safeAreaInsets 避开状态栏，左侧 chevron-down 玻璃圆、
  专辑名居中灰字、右侧播放列表玻璃圆；封面宽 = 屏幕宽 − 48、圆角 12、阴影，
  背景是模糊封面（blur 80）+ 黑色 0.35 遮罩，无封面时用深色渐变占位；
  标题 20pt 粗体左对齐、艺人 18pt 灰字、右侧 "…" 按钮；进度条左侧已播时间、
  右侧剩余时间带减号（如 -3:21）；控制键全白、无播放圆底，随机 / 循环
  激活态用 Apple Music 粉 `#FA2D48`（`Color.appleMusicPink`，永远写完整
  `Color.xxx`，绝不在 `.foregroundStyle` 里写 `.accentColor`——那曾导致 CI
  崩溃）；音量条用系统 MPVolumeView，两侧扬声器图标；底行左歌词图标、右
  AirPlay（AVRoutePickerView）+ 播放列表；删掉了 "Audio via demo"、
  "Resolving audio…" 和胶囊 Lyrics 按钮，加载中显示“正在加载音频…”。
- **迷你播放器**：玻璃条、封面 44、白色播放/暂停 + 下一曲、底部粉色进度线。
- **中文**：标签页 首页 / 搜索 / 设置；问候按时段（早上好 / 下午好 /
  晚上好）；“为你推荐”“喜欢的歌曲”“演示歌曲（无需登录）”“连接 Spotify”
  “搜索歌曲、艺人”“没有找到结果，换个歌名或艺人试试”“歌词”“播放列表”
  “关闭”“正在搜索…”“同步偏移”等；设置页、报错、未知艺人/歌曲（未知艺人/
  未知歌曲）全部中文。
- **0:00 / 0:00 bug**：演示曲目时长用 ffprobe 实测写入 DemoLibrary——
  Song 1 372.7s、Song 2 426.0s、Song 9 389.4s；播放器另从 AVAsset
  `load(.duration)` 读真实时长（`assetDuration`），`duration` 优先顺序：
  item.duration → assetDuration → track.duration。
- **版本**：VERSION `0.2.0-beta.1`，project.yml MARKETING_VERSION `0.2.0`，
  preflight 期望版本同步改为 `0.2.0-beta.1`。

## Current stage (v0.1.0)
(Playlists / Liked / Discover Weekly / Daily Mix via user login, Demo mode
with 3 tracks and no login), audio chain Piped → YouTube InnerTube →
NetEase via AVPlayer, LRCLIB synced lyrics with tap-to-seek and ±0.5s
offset, mini-player → full player (matchedGeometryEffect), background
audio + Now Playing.

## Null-tolerance rule (from Spotube v6.2.0, 2026-12-16)
Spotify returned `biography.text: null` and Spotube's Kotlin parser
crashed with JsonDecodingException. Rule for this repo: every Codable
model uses `decodeIfPresent` / Optional fields with defaults; never
force-unwrap server data. XCTest proves null-heavy Spotify payloads and
malformed LRC lines parse without crashing. AVPlayer only ever receives
MP4/M4A (AAC) audio URLs — Opus/WebM streams are skipped, never handed
to the player (that was Spotube's silent "stuck at 00:00" failure).

## Known limits
- No App Store: unsigned IPA, sideload only (AltStore / Sideloadly /
  TrollStore). Spotify Client ID is a placeholder (`YOUR_SPOTIFY_CLIENT_ID`)
  until the user sets it — see README.md.
- Spotify `/v1/recommendations` is deprecated for new apps (2024-11-27);
  recommendations come from Discover Weekly / Daily Mix playlists.
- Piped instances can die; fallback chain exists for that reason.
- Tokens stored in UserDefaults for this beta (TODO: Keychain).

## CI
- `.github/workflows/build-ios.yml`: macos-latest, XcodeGen generate,
  simulator XCTest, unsigned Release IPA → artifact
  `GlassMusic-unsigned-ipa` (30 days).
- Local preflight: `python3 scripts/glassmusic_preflight.py`
  (on Gongban use `python`, not `python3` — verified PASS 2026-12-16).

## CI status (2026-12-16)
- Local commit `119939e` (22 files) done; GitHub repo
  `mistriver-lab/GlassMusic` (private) created; remote `origin` configured.
- Push NOT yet done: the sandboxed MuseLink exec session blocks git's
  subprocesses (`sh.exe: couldn't create signal pipe, Win32 error 5`) and
  Windows schannel has no credentials there, so `git push` fails from
  this session. Run this once from a normal PowerShell on Gongban:
  `cd C:\Users\21920\Desktop\GlassMusic; git push -u origin main`
  CI then builds the unsigned IPA automatically; watch it with
  `gh run watch` or at https://github.com/mistriver-lab/GlassMusic/actions
