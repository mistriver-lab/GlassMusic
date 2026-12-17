"""Offline static preflight checks for GlassMusic (no Xcode needed).

Checks:
  1. Balanced braces / parens / brackets per .swift file
     (comments and string literals stripped first).
  2. No force-unwraps on network data in Sources/ (`as!`, `try!`,
     or `identifier!` after an identifier/property access).
  3. Zero SPM dependencies in project.yml (no `packages:` key).
  4. Info.plist declares UIBackgroundModes audio.
  5. Every expected app type is defined exactly once.
  6. No secret-looking tokens in the tree.

Usage: python3 scripts/glassmusic_preflight.py [--root .]
Exit code 0 = all checks pass.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

EXPECTED_TYPES = [
    "Track", "SpotifyTrack", "SpotifyArtist", "SpotifyPlaylist",
    "SpotifyAlbum", "SpotifyImage", "SpotifyBiography",
    "SpotifyService", "SpotifyConfig", "SpotifyTokenResponse",
    "SpotifySearchAllResponse",
    "AudioService", "LyricsService", "LRCLIBResponse",
    "LyricLine", "LyricParser", "DemoLibrary",
    "LibraryStore", "LocalPlaylist",
    "DownloadManager", "DownloadedTrack",
    "AudioPlayerManager", "GlassMusicApp", "ContentView",
    "HomeView", "SearchView", "FullPlayerView", "MiniPlayerView",
    "LyricsView", "TrackRow", "ArtworkView",
    "LibraryView", "BrowseView", "TrackMenuButtons", "AddToPlaylistSheet",
    "PipedSearchResponse", "PipedStreamsResponse", "PipedAudioStream",
    "PipedErrorResponse",
    "RealAudioService", "MatchCandidate", "RealSearchResult",
    "NetEaseSearchResponse", "NetEasePlayerResponse",
]

FORCE_UNWRAP_RE = re.compile(r"\b[A-Za-z_][\w.]*!")
AS_BANG_RE = re.compile(r"\bas!")
TRY_BANG_RE = re.compile(r"\btry!")


def strip_swift(source: str) -> str:
    out: list[str] = []
    i, n = 0, len(source)
    in_line = False
    block = 0
    string: str | None = None
    while i < n:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""
        if in_line:
            if ch == "\n":
                in_line = False
                out.append("\n")
            i += 1
            continue
        if block > 0:
            if ch == "/" and nxt == "*":
                block += 1
                i += 2
            elif ch == "*" and nxt == "/":
                block -= 1
                i += 2
            elif ch == "\n":
                out.append("\n")
                i += 1
            else:
                i += 1
            continue
        if string is not None:
            if ch == "\\" and i + 1 < n:
                i += 2
                continue
            if string == "triple" and source[i:i + 3] == '"""':
                string = None
                i += 3
                continue
            if string == "single" and ch == '"':
                string = None
                i += 1
                continue
            if ch == "\n":
                out.append("\n")
            i += 1
            continue
        if ch == "/" and nxt == "/":
            in_line = True
            i += 2
        elif ch == "/" and nxt == "*":
            block = 1
            i += 2
        elif source[i:i + 3] == '"""':
            string = "triple"
            i += 3
        elif ch == '"':
            string = "single"
            i += 1
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def check_balanced(path: Path, cleaned: str) -> list[str]:
    pairs = {"{": "}", "(": ")", "[": "]"}
    stack: list[tuple[str, int]] = []
    errors: list[str] = []
    for lineno, line in enumerate(cleaned.splitlines(), 1):
        for ch in line:
            if ch in pairs:
                stack.append((ch, lineno))
            elif ch in pairs.values():
                if not stack:
                    errors.append(f"{path}: line {lineno}: unmatched closing '{ch}'")
                else:
                    opener, open_line = stack.pop()
                    if pairs[opener] != ch:
                        errors.append(
                            f"{path}: line {lineno}: '{ch}' closes '{opener}' opened on line {open_line}"
                        )
    for opener, open_line in stack:
        errors.append(f"{path}: line {open_line}: unclosed '{opener}'")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", default=".")
    args = parser.parse_args()
    root = Path(args.root)
    errors: list[str] = []

    swift_files = sorted(root.rglob("*.swift"))
    if not swift_files:
        print("FAIL: no .swift files found")
        return 1

    defined: dict[str, int] = {}
    for path in swift_files:
        source = path.read_text(encoding="utf-8")
        cleaned = strip_swift(source)
        errors.extend(check_balanced(path, cleaned))
        if path.parts[0] == "Sources" or "Sources" in path.parts:
            for lineno, line in enumerate(cleaned.splitlines(), 1):
                if AS_BANG_RE.search(line) or TRY_BANG_RE.search(line):
                    errors.append(f"{path}:{lineno}: force-unwrap 'as!'/'try!' — {line.strip()}")
                    continue
                for m in FORCE_UNWRAP_RE.finditer(line):
                    # Exclude `!=` (regex already requires identifier directly before '!').
                    errors.append(f"{path}:{lineno}: possible force-unwrap '{m.group(0)}' — {line.strip()}")
        for m in re.finditer(r"\b(?:struct|class|enum|actor|protocol)\s+([A-Za-z_]\w*)", cleaned):
            defined[m.group(1)] = defined.get(m.group(1), 0) + 1

    for name in EXPECTED_TYPES:
        count = defined.get(name, 0)
        if count == 0:
            errors.append(f"missing expected type: {name}")
        elif count > 1:
            errors.append(f"type defined {count}x (expected 1x): {name}")

    project_yml = root / "project.yml"
    if not project_yml.exists():
        errors.append("missing project.yml")
    elif "packages:" in project_yml.read_text(encoding="utf-8"):
        errors.append("project.yml declares SPM packages — GlassMusic must have ZERO external dependencies")

    plist = root / "Sources" / "Info.plist"
    if not plist.exists():
        errors.append("missing Sources/Info.plist")
    else:
        text = plist.read_text(encoding="utf-8")
        if "UIBackgroundModes" not in text or "<string>audio</string>" not in text:
            errors.append("Info.plist is missing UIBackgroundModes audio")

    version = (root / "VERSION").read_text(encoding="utf-8").strip() if (root / "VERSION").exists() else ""
    if version != "0.4.0-beta.1":
        errors.append(f"VERSION is {version!r}, expected '0.4.0-beta.1'")

    secret_re = re.compile(r"gho_|ghp_|github_pat_|password\s*=\s*['\"][^'\"]+['\"]", re.IGNORECASE)
    for path in sorted(root.rglob("*")):
        if path.is_file() and path.suffix in {".swift", ".yml", ".yaml", ".md", ".plist"}:
            if secret_re.search(path.read_text(encoding="utf-8", errors="ignore")):
                errors.append(f"possible secret in {path}")

    if errors:
        print(f"FAIL: {len(errors)} issue(s)")
        for e in errors:
            print(f"  - {e}")
        return 1
    print(f"PASS: {len(swift_files)} Swift files, {len(EXPECTED_TYPES)} expected types, zero SPM deps, no force-unwraps")
    return 0


if __name__ == "__main__":
    sys.exit(main())
