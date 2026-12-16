import SwiftUI

// MARK: - Shared track row

struct TrackRow: View {
    let track: Track

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(url: track.artworkURL, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.displayTitle)
                    .lineLimit(1)
                Text(track.displayArtist)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if let duration = track.duration, duration > 0 {
                Text(duration.mmss)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }
}

struct ArtworkView: View {
    let url: URL?
    let size: CGFloat

    var body: some View {
        Group {
            if let url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        fallback
                    }
                }
            } else {
                fallback
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.18))
    }

    private var fallback: some View {
        ZStack {
            LinearGradient(
                colors: [.blue, .purple],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "music.note")
                .foregroundStyle(.white)
        }
    }
}

extension TimeInterval {
    var mmss: String {
        guard isFinite, self >= 0 else { return "–:––" }
        let total = Int(self)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - Home

struct HomeView: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @EnvironmentObject private var spotify: SpotifyService
    @Environment(\.openURL) private var openURL

    @State private var madeForYou: [SpotifyPlaylist] = []
    @State private var liked: [Track] = []
    @State private var isLoading = false
    @State private var expandedPlaylist: SpotifyPlaylist?
    @State private var expandedTracks: [Track] = []
    @State private var isLoadingPlaylist = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    if !spotify.isLoggedIn {
                        loginCard
                    }
                    madeForYouSection
                    likedSection
                    demoSection
                }
                .padding(.vertical)
            }
            .navigationTitle("Home")
            .task { await load() }
            .refreshable { await load() }
            .sheet(item: $expandedPlaylist) { playlist in
                PlaylistSheet(playlist: playlist, tracks: expandedTracks, isLoading: isLoadingPlaylist)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Good evening")
                .font(.title2.bold())
            if let name = spotify.userProfile?.displayName, !name.isEmpty {
                Text(name)
                    .foregroundStyle(.secondary)
            } else if spotify.isLoggedIn {
                Text("Signed in to Spotify")
                    .foregroundStyle(.secondary)
            } else {
                Text("Demo mode — no login needed")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
    }

    private var loginCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Spotify recommendations, free audio")
                .font(.headline)
            Text("Connect Spotify to get Discover Weekly, Daily Mix and your liked songs. Audio plays from free sources (Piped / YouTube / NetEase) — no Premium needed.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if SpotifyConfig.isConfigured {
                Button("Connect Spotify") {
                    if let url = spotify.authorizationURL() {
                        openURL(url)
                    }
                }
                .buttonStyle(.borderedProminent)
            } else {
                Text("Set your Spotify Client ID first — see README.md.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }

    private var madeForYouSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Made For You")
                .font(.headline)
                .padding(.horizontal)
            if madeForYou.isEmpty {
                Text(spotify.isLoggedIn ? "No Discover Weekly / Daily Mix found in your playlists yet." : "Sign in to Spotify to see Discover Weekly and Daily Mix here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(madeForYou, id: \.id) { playlist in
                            Button {
                                Task { await openPlaylist(playlist) }
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    ArtworkView(url: playlist.artworkURL, size: 140)
                                    Text(playlist.name)
                                        .font(.subheadline.bold())
                                        .lineLimit(1)
                                        .frame(width: 140, alignment: .leading)
                                    if let count = playlist.trackCount {
                                        Text("\(count) tracks")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
    }

    private var likedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Liked Songs")
                .font(.headline)
                .padding(.horizontal)
            if liked.isEmpty {
                Text(spotify.isLoggedIn ? "You have no liked songs yet, or they failed to load." : "Sign in to Spotify to see your liked songs.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
            } else {
                ForEach(liked.prefix(10)) { track in
                    Button {
                        Task { await player.play(track: track, in: liked) }
                    } label: {
                        TrackRow(track: track)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal)
                }
            }
        }
    }

    private var demoSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Demo Tracks — plays without login")
                .font(.headline)
                .padding(.horizontal)
            ForEach(DemoLibrary.tracks) { track in
                Button {
                    Task { await player.play(track: track, in: DemoLibrary.tracks) }
                } label: {
                    TrackRow(track: track)
                }
                .buttonStyle(.plain)
                .padding(.horizontal)
            }
        }
    }

    private func load() async {
        guard spotify.isLoggedIn, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        madeForYou = await spotify.fetchMadeForYou()
        liked = await spotify.fetchLikedTracks()
    }

    private func openPlaylist(_ playlist: SpotifyPlaylist) async {
        expandedPlaylist = playlist
        isLoadingPlaylist = true
        expandedTracks = await spotify.fetchPlaylistTracks(playlist.id)
        isLoadingPlaylist = false
    }
}

private struct PlaylistSheet: View {
    let playlist: SpotifyPlaylist
    let tracks: [Track]
    let isLoading: Bool
    @EnvironmentObject private var player: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Loading tracks…")
                } else if tracks.isEmpty {
                    Text("No tracks in this playlist, or loading failed.")
                        .foregroundStyle(.secondary)
                } else {
                    List(tracks) { track in
                        Button {
                            Task {
                                await player.play(track: track, in: tracks)
                                dismiss()
                            }
                        } label: {
                            TrackRow(track: track)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle(playlist.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

extension SpotifyPlaylist: Identifiable {}
