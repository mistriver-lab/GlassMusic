import AVFoundation
import Foundation
import MediaPlayer
import SwiftUI

// MARK: - Playback engine (AVPlayer + queue + Now Playing)
//
// Progress is polled by the views with TimelineView (0.25s) — no
// periodic time observer token to manage, so this class needs no deinit.

@MainActor
final class AudioPlayerManager: ObservableObject {
    enum RepeatMode: String, CaseIterable {
        case off, all, one
        var label: String {
            switch self {
            case .off: return "Off"
            case .all: return "All"
            case .one: return "One"
            }
        }
    }

    @Published private(set) var currentTrack: Track?
    @Published private(set) var queue: [Track] = []
    @Published private(set) var currentIndex: Int = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var isResolving = false
    @Published private(set) var resolveError: String?
    @Published private(set) var resolvedSource: AudioService.ResolvedSource?
    @Published private(set) var lyricLines: [LyricLine] = []
    @Published private(set) var lyricsSynced = false
    @Published var shuffleEnabled = false
    @Published var repeatMode: RepeatMode = .off

    /// Lyrics sync offset in seconds, adjustable in +/-0.5s steps from the UI.
    @AppStorage("GlassMusic.lyricsOffset") var lyricsOffset: Double = 0

    private let player = AVPlayer()
    private var finishObserver: NSObjectProtocol?

    init() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // Audio session setup is best-effort on first launch.
        }
        setupRemoteCommands()
    }

    var duration: TimeInterval {
        guard let item = player.currentItem else { return 0 }
        let seconds = item.duration.seconds
        return seconds.isFinite && seconds > 0 ? seconds : (currentTrack?.duration ?? 0)
    }

    func currentTime() -> TimeInterval {
        let seconds = player.currentTime().seconds
        return seconds.isFinite && seconds >= 0 ? seconds : 0
    }

    func currentLineIndex() -> Int? {
        LyricParser.lineIndex(at: currentTime() + lyricsOffset, in: lyricLines)
    }

    // MARK: - Queue / playback

    func play(track: Track, in list: [Track]) async {
        let index = list.firstIndex(of: track) ?? 0
        queue = list
        currentIndex = index
        await loadCurrent()
    }

    func playPause() {
        if isPlaying {
            player.pause()
            isPlaying = false
        } else if player.currentItem != nil {
            player.play()
            isPlaying = true
        } else if let track = currentTrack {
            Task { await play(track: track, in: queue.isEmpty ? [track] : queue) }
        }
        updateNowPlaying()
    }

    func next() {
        guard !queue.isEmpty else { return }
        if shuffleEnabled {
            var nextIndex = currentIndex
            if queue.count > 1 {
                repeat { nextIndex = Int.random(in: 0..<queue.count) } while nextIndex == currentIndex
            }
            currentIndex = nextIndex
        } else {
            currentIndex = (currentIndex + 1) % queue.count
        }
        Task { await loadCurrent() }
    }

    func previous() {
        guard !queue.isEmpty else { return }
        if currentTime() > 3 {
            seek(to: 0)
            return
        }
        currentIndex = currentIndex == 0 ? queue.count - 1 : currentIndex - 1
        Task { await loadCurrent() }
    }

    func seek(to seconds: TimeInterval) {
        let time = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        player.seek(to: time)
        updateNowPlaying()
    }

    func cycleRepeat() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
    }

    func adjustLyricsOffset(by delta: Double) {
        lyricsOffset = (lyricsOffset + delta).rounded(toPlaces: 1)
        if lyricsOffset > 5 { lyricsOffset = 5 }
        if lyricsOffset < -5 { lyricsOffset = -5 }
    }

    // MARK: - Loading

    private func loadCurrent() async {
        guard queue.indices.contains(currentIndex) else { return }
        let track = queue[currentIndex]
        currentTrack = track
        resolveError = nil
        resolvedSource = nil
        lyricLines = []
        lyricsSynced = false
        isResolving = true

        // Lyrics load in parallel with audio resolution.
        let lyricsTask = Task { await LyricsService.fetch(for: track) }

        guard let resolved = await AudioService.resolve(track) else {
            isResolving = false
            isPlaying = false
            resolveError = "Could not resolve audio for “\(track.displayTitle)” — all sources failed (Piped / YouTube / NetEase). Check your proxy and try again."
            return
        }
        resolvedSource = resolved.source
        let item = AVPlayerItem(url: resolved.url)
        if let observer = finishObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        finishObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.handleFinished() }
        }
        player.replaceCurrentItem(with: item)
        player.play()
        isPlaying = true
        isResolving = false
        updateNowPlaying()

        let lyrics = await lyricsTask.value
        // Only apply if the user has not moved on to another track.
        if currentTrack?.id == track.id {
            lyricLines = lyrics.lines
            lyricsSynced = lyrics.isSynced
        }
    }

    private func handleFinished() {
        switch repeatMode {
        case .one:
            seek(to: 0)
            player.play()
            isPlaying = true
        case .all:
            next()
        case .off:
            if currentIndex + 1 < queue.count {
                next()
            } else {
                isPlaying = false
            }
        }
        updateNowPlaying()
    }

    // MARK: - Now Playing / remote commands

    func updateNowPlaying() {
        var info: [String: Any] = [:]
        if let track = currentTrack {
            info[MPMediaItemPropertyTitle] = track.displayTitle
            info[MPMediaItemPropertyArtist] = track.displayArtist
            info[MPMediaItemPropertyAlbumTitle] = track.album
            info[MPMediaItemPropertyPlaybackDuration] = duration
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime()
            info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if self?.isPlaying == false { self?.playPause() }
            }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if self?.isPlaying == true { self?.playPause() }
            }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
    }
}

private extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let divisor = pow(10.0, Double(places))
        return (self * divisor).rounded() / divisor
    }
}
