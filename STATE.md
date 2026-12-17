# GlassMusic — project state

## Metadata
- **Project**: `GlassMusic` — Apple Music-style iOS music player
- **Path on Gongban**: `C:\Users\21920\Desktop\GlassMusic`
- **Repo**: `mistriver-lab/GlassMusic` (private)
- **Version**: `0.2.0-beta.1` (see `VERSION`)
- **Stack**: Swift 6.0 / iOS 26+ / XcodeGen, ZERO external SPM dependencies
  (only AVFoundation / AVPlayer + URLSession + SwiftUI + MediaPlayer)
- **Sibling reference project**: `C:\Users\21920\Desktop\ipa开发`
  (GlassMPV, `mistriver-lab/GlassMPV` + `GlassMPV-Public`) — workflow
  mirrored from it, GlassMPV itself untouched.

## Current stage — v0.2.0-beta.1 (2026-12-17, 本地未推)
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
