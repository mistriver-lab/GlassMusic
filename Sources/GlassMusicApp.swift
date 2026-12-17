import SwiftUI

@main
struct GlassMusicApp: App {
    @StateObject private var player = AudioPlayerManager()
    @StateObject private var spotify = SpotifyService()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(player)
                .environmentObject(spotify)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    Task {
                        if await spotify.handleCallback(url: url) {
                            await spotify.fetchProfile()
                        }
                    }
                }
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @State private var selectedTab = 0
    @State private var showFullPlayer = false
    @Namespace private var playerNamespace

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView()
                .tabItem { Label("首页", systemImage: "house.fill") }
                .tag(0)
            SearchView()
                .tabItem { Label("搜索", systemImage: "magnifyingglass") }
                .tag(1)
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape.fill") }
                .tag(2)
        }
        .safeAreaInset(edge: .bottom) {
            if player.currentTrack != nil && !showFullPlayer {
                MiniPlayerView(namespace: playerNamespace) {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                        showFullPlayer = true
                    }
                }
                .matchedGeometryEffect(id: "playerCard", in: playerNamespace)
                .padding(.horizontal, 8)
            }
        }
        .overlay {
            if showFullPlayer {
                FullPlayerView(namespace: playerNamespace) {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                        showFullPlayer = false
                    }
                }
                .matchedGeometryEffect(id: "playerCard", in: playerNamespace)
                .ignoresSafeArea()
            }
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var spotify: SpotifyService
    @EnvironmentObject private var player: AudioPlayerManager
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            List {
                Section("Spotify") {
                    if SpotifyConfig.isConfigured {
                        if spotify.isLoggedIn {
                            HStack {
                                Text("已登录")
                                Spacer()
                                Text(spotify.userProfile?.displayName ?? spotify.userProfile?.id ?? "")
                                    .foregroundStyle(.secondary)
                            }
                            Button("退出登录", role: .destructive) {
                                spotify.signOut()
                            }
                        } else {
                            Text("连接 Spotify 后可以看到你的歌单、喜欢的歌曲和为你推荐（每日推荐 / 每日混音）。不需要 Premium，音频仍来自免费音源。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Button("连接 Spotify") {
                                if let url = spotify.authorizationURL() {
                                    openURL(url)
                                }
                            }
                        }
                    } else {
                        Text("尚未设置 Spotify Client ID。请按 README.md 的说明，在 SpotifyService.swift 的 SpotifyConfig.clientID 里填入你的 Client ID。演示模式无需登录也能用。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Section("演示模式") {
                    Text("内置 3 首演示歌曲，无需登录即可播放。打开「首页」，点任意一首演示歌曲即可。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("歌词") {
                    HStack {
                        Text("同步偏移")
                        Spacer()
                        Button("−0.5s") { player.adjustLyricsOffset(by: -0.5) }
                        Text(String(format: "%+.1fs", player.lyricsOffset))
                            .monospacedDigit()
                            .frame(minWidth: 56)
                        Button("+0.5s") { player.adjustLyricsOffset(by: 0.5) }
                    }
                    Text("歌词高亮的句子如果总是偏早或偏晚，在这里调整。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("关于") {
                    Text("GlassMusic 0.2.0-beta.1——苹果音乐风格播放器。Spotify 提供歌单与推荐，Piped / YouTube / NetEase 提供免费音频，LRCLIB 提供同步歌词。未上架应用商店，仅可侧载安装（AltStore / Sideloadly / TrollStore）。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
        }
    }
}
