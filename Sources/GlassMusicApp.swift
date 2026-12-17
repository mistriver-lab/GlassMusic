import SwiftUI

@main
struct GlassMusicApp: App {
    @StateObject private var player = AudioPlayerManager()
    @StateObject private var spotify = SpotifyService()
    @StateObject private var library = LibraryStore()
    @StateObject private var downloads = DownloadManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(player)
                .environmentObject(spotify)
                .environmentObject(library)
                .environmentObject(downloads)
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
    @EnvironmentObject private var library: LibraryStore
    @State private var selectedTab = 0
    @State private var showFullPlayer = false
    @Namespace private var playerNamespace

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView()
                .tabItem { Label("首页", systemImage: "house.fill") }
                .tag(0)
            BrowseView()
                .tabItem { Label("浏览", systemImage: "square.grid.2x2.fill") }
                .tag(1)
            LibraryView()
                .tabItem { Label("我的音乐", systemImage: "music.note.list") }
                .tag(2)
            SearchView()
                .tabItem { Label("搜索", systemImage: "magnifyingglass") }
                .tag(3)
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape.fill") }
                .tag(4)
        }
        .task {
            // 播放回调：开始播一首歌就记进「最近播放」；自动切歌跳过黑名单。
            player.onTrackStarted = { track in
                library.addRecent(track)
            }
            player.isTrackBlocked = { track in
                library.isBlacklisted(track)
            }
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
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: DownloadManager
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
                        VStack(alignment: .leading, spacing: 4) {
                            Text("现在还登不上 Spotify，需要先填 Client ID，三步：")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Text("1. 打开 Spotify for Developers，创建一个 App")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Text("2. 把回调地址填成 glassmusic://spotify-callback")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Text("3. 把 Client ID 填进 SpotifyService.swift 的 SpotifyConfig.clientID，重新编译安装")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Section("音源") {
                    HStack {
                        Text("播放顺序")
                        Spacer()
                        Text("Piped → YouTube → NetEase")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("当前这首在用")
                        Spacer()
                        Text(player.resolvedSource?.label ?? "尚未播放")
                            .foregroundStyle(.secondary)
                    }
                    Text("演示歌曲走直链；已下载的歌优先播本地文件，离线也能播。Piped / YouTube / NetEase 按顺序自动切换，哪个能播用哪个。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("真实音源诊断") {
                    HStack {
                        Text("Piped 实例")
                        Spacer()
                        Text(RealAudioService.lastInstanceUsed?.replacingOccurrences(of: "https://", with: "") ?? "尚未使用")
                            .foregroundStyle(.secondary)
                    }
                    if let lastError = RealAudioService.lastResolveError {
                        Text("上次解析失败：\(lastError)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Text("搜索走 Piped（已验证可用的实例优先），按 Spotube 的打分表给匹配度，音频只取 AAC（itag 140）。2026-12-17 实测：Piped 搜索可用，但取流被 YouTube 要求验证（Sign in to confirm you're not a bot），所以真歌能否播出取决于实例当天是否被封——能搜到不等于能播，播不动时这里会显示具体原因。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("黑名单") {
                    if library.blacklistedTrackIDs.isEmpty && library.blacklistedArtists.isEmpty {
                        Text("黑名单是空的。长按一首歌选「加入黑名单」，自动切歌时会跳过它；也可以拉黑整个艺人。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(library.blacklistedTrackIDs, id: \.self) { id in
                            HStack {
                                Text(id)
                                    .lineLimit(1)
                                Spacer()
                                Button("移出") {
                                    library.removeBlacklistedTrack(id: id)
                                }
                                .foregroundStyle(Color.appleMusicPink)
                            }
                        }
                        ForEach(library.blacklistedArtists, id: \.self) { artist in
                            HStack {
                                Text("艺人：\(artist)")
                                    .lineLimit(1)
                                Spacer()
                                Button("移出") {
                                    library.removeBlacklistedArtist(artist)
                                }
                                .foregroundStyle(Color.appleMusicPink)
                            }
                        }
                    }
                }
                Section("演示模式") {
                    Text("内置 9 首演示歌曲，无需登录即可播放。打开「首页」，点任意一首演示歌曲即可。")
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
                    Text("GlassMusic 0.4.0-beta.1——苹果音乐风格播放器。Spotify 提供歌单与推荐，Piped / YouTube / NetEase 提供免费音频，LRCLIB 提供同步歌词。未上架应用商店，仅可侧载安装（AltStore / Sideloadly / TrollStore）。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
        }
    }
}
