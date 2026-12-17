import SwiftUI

// MARK: - Mini player (bottom bar, tap to expand)

struct MiniPlayerView: View {
    let namespace: Namespace.ID
    let onExpand: () -> Void
    @EnvironmentObject private var player: AudioPlayerManager

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            Button(action: onExpand) {
                HStack(spacing: 12) {
                    ArtworkView(url: player.currentTrack?.artworkURL, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(player.currentTrack?.displayTitle ?? "")
                            .lineLimit(1)
                        Text(player.currentTrack?.displayArtist ?? "")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button {
                        player.playPause()
                    } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                .overlay(alignment: .bottom) {
                    GeometryReader { geo in
                        Rectangle()
                            .fill(Color.accentColor)
                            .frame(width: geo.size.width * progressFraction, height: 2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 2)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var progressFraction: CGFloat {
        let duration = player.duration
        guard duration > 0 else { return 0 }
        return CGFloat(min(max(player.currentTime() / duration, 0), 1))
    }
}

// MARK: - Full player (Apple Music style)

struct FullPlayerView: View {
    let namespace: Namespace.ID
    let onCollapse: () -> Void
    @EnvironmentObject private var player: AudioPlayerManager

    @State private var showLyrics = false
    @State private var showQueue = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            ZStack {
                Color.black.ignoresSafeArea()
                if let url = player.currentTrack?.artworkURL {
                    AsyncImage(url: url) { phase in
                        if case .success(let image) = phase {
                            image
                                .resizable()
                                .scaledToFill()
                                .blur(radius: 80)
                                .opacity(0.55)
                                .scaleEffect(1.4)
                        }
                    }
                    .ignoresSafeArea()
                }
                LinearGradient(
                    colors: [.clear, .black.opacity(0.55)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                VStack(spacing: 20) {
                    HStack {
                        Button(action: onCollapse) {
                            Image(systemName: "chevron.down")
                                .font(.title3.bold())
                                .padding(10)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        Spacer()
                        Text(player.currentTrack?.album ?? "Now Playing")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            showQueue = true
                        } label: {
                            Image(systemName: "list.bullet")
                                .font(.title3)
                                .padding(10)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                    }

                    Spacer()

                    ArtworkView(url: player.currentTrack?.artworkURL, size: 300)
                        .shadow(radius: 24)

                    VStack(spacing: 4) {
                        Text(player.currentTrack?.displayTitle ?? "")
                            .font(.title2.bold())
                            .lineLimit(1)
                        Text(player.currentTrack?.displayArtist ?? "")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    VStack(spacing: 6) {
                        Slider(
                            value: Binding(
                                get: { player.currentTime() },
                                set: { player.seek(to: $0) }
                            ),
                            in: 0...max(player.duration, 1)
                        )
                        HStack {
                            Text(player.currentTime().mmss)
                            Spacer()
                            Text(player.duration.mmss)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    }

                    if player.isResolving {
                        ProgressView("Resolving audio…")
                    }
                    if let error = player.resolveError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                    }
                    if let source = player.resolvedSource {
                        Text("Audio via \(source.rawValue)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 36) {
                        Button {
                            player.shuffleEnabled.toggle()
                        } label: {
                            Image(systemName: "shuffle")
                                .font(.title3)
                                .foregroundStyle(player.shuffleEnabled ? Color.accentColor : Color.primary)
                        }
                        Button { player.previous() } label: {
                            Image(systemName: "backward.fill")
                                .font(.largeTitle)
                        }
                        Button { player.playPause() } label: {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 44))
                                .frame(width: 84, height: 84)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        Button { player.next() } label: {
                            Image(systemName: "forward.fill")
                                .font(.largeTitle)
                        }
                        Button { player.cycleRepeat() } label: {
                            Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                                .font(.title3)
                                .foregroundStyle(player.repeatMode == .off ? Color.primary : Color.accentColor)
                        }
                    }

                    Button {
                        showLyrics = true
                    } label: {
                        Label("Lyrics", systemImage: "text.quote")
                            .font(.headline)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .background(.ultraThinMaterial, in: Capsule())
                    }

                    Spacer()
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .padding(.bottom, 32)
            }
            .sheet(isPresented: $showLyrics) {
                LyricsView()
            }
            .sheet(isPresented: $showQueue) {
                QueueSheet()
            }
        }
    }
}

private struct QueueSheet: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(player.queue) { track in
                Button {
                    Task {
                        await player.play(track: track, in: player.queue)
                        dismiss()
                    }
                } label: {
                    HStack {
                        TrackRow(track: track)
                        if track.id == player.currentTrack?.id {
                            Image(systemName: "waveform")
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("Up Next")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
