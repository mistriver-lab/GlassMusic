# GlassMusic — project state

## Metadata
- **Project**: `GlassMusic` — Apple Music-style iOS music player
- **Path on Gongban**: `C:\Users\21920\Desktop\GlassMusic`
- **Repo**: `mistriver-lab/GlassMusic` (private)
- **Version**: `0.1.0-beta.1` (see `VERSION`)
- **Stack**: Swift 6.0 / iOS 26+ / XcodeGen, ZERO external SPM dependencies
  (only AVFoundation / AVPlayer + URLSession + SwiftUI + MediaPlayer)
- **Sibling reference project**: `C:\Users\21920\Desktop\ipa开发`
  (GlassMPV, `mistriver-lab/GlassMPV` + `GlassMPV-Public`) — workflow
  mirrored from it, GlassMPV itself untouched.

## Current stage
`v0.1.0-beta.1` MVP created 2026-12-16: Home/Search, Spotify metadata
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
