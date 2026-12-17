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
    var cornerRadius: CGFloat?

    init(url: URL?, size: CGFloat, cornerRadius: CGFloat? = nil) {
        self.url = url
        self.size = size
        self.cornerRadius = cornerRadius
    }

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
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius ?? size * 0.18))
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
            .navigationTitle("首页")
            .task { await load() }
            .refreshable { await load() }
            .sheet(item: $expandedPlaylist) { playlist in
                PlaylistSheet(playlist: playlist, tracks: expandedTracks, isLoading: isLoadingPlaylist)
            }
        }
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 12 {
            return "早上好"
        } else if hour < 18 {
            return "下午好"
        } else {
            return "晚上好"
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(greeting)
                .font(.title2.bold())
            if let name = spotify.userProfile?.displayName, !name.isEmpty {
                Text(name)
                    .foregroundStyle(.secondary)
            } else if spotify.isLoggedIn {
                Text("已登录 Spotify")
                    .foregroundStyle(.secondary)
            } else {
                Text("演示模式，无需登录")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
    }

    private var loginCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Spotify 推荐，免费听歌")
                .font(.headline)
            Text("连接 Spotify 后可以看到每日推荐、每日混音和你喜欢的歌曲，音频来自免费音源（Piped / YouTube / NetEase），不需要 Premium。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if SpotifyConfig.isConfigured {
                Button("连接 Spotify") {
                    if let url = spotify.authorizationURL() {
                        openURL(url)
                    }
                }
                .buttonStyle(.borderedProminent)
            } else {
                Text("请先设置 Spotify Client ID，详见 README.md。")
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
            Text("为你推荐")
                .font(.headline)
                .padding(.horizontal)
            if madeForYou.isEmpty {
                Text(spotify.isLoggedIn ? "还没有找到每日推荐 / 每日混音。" : "登录 Spotify 后，这里会显示每日推荐和每日混音。")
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
                                        Text("\(count) 首歌曲")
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
            Text("喜欢的歌曲")
                .font(.headline)
                .padding(.horizontal)
            if liked.isEmpty {
                Text(spotify.isLoggedIn ? "还没有喜欢的歌曲，或加载失败。" : "登录 Spotify 后，这里会显示你喜欢的歌曲。")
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
            Text("演示歌曲（无需登录）")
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
                    ProgressView("正在加载歌曲…")
                } else if tracks.isEmpty {
                    Text("这个播放列表里没有歌曲，或加载失败。")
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
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}

extension SpotifyPlaylist: Identifiable {}
