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
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(0)
            SearchView()
                .tabItem { Label("Search", systemImage: "magnifyingglass") }
                .tag(1)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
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
                                Text("Signed in")
                                Spacer()
                                Text(spotify.userProfile?.displayName ?? spotify.userProfile?.id ?? "")
                                    .foregroundStyle(.secondary)
                            }
                            Button("Sign out", role: .destructive) {
                                spotify.signOut()
                            }
                        } else {
                            Text("Connect Spotify to see your playlists, liked songs and Made For You (Discover Weekly / Daily Mix). No Premium needed — audio still comes from free sources.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Button("Connect Spotify") {
                                if let url = spotify.authorizationURL() {
                                    openURL(url)
                                }
                            }
                        }
                    } else {
                        Text("Spotify Client ID is not set yet. See README.md: create a Spotify Developer app and paste its Client ID into SpotifyConfig.clientID in SpotifyService.swift. Demo mode below works without any login.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Section("Demo mode") {
                    Text("3 built-in demo tracks play with no login at all. Open the Home tab and tap any demo track.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Lyrics") {
                    HStack {
                        Text("Sync offset")
                        Spacer()
                        Button("−0.5s") { player.adjustLyricsOffset(by: -0.5) }
                        Text(String(format: "%+.1fs", player.lyricsOffset))
                            .monospacedDigit()
                            .frame(minWidth: 56)
                        Button("+0.5s") { player.adjustLyricsOffset(by: 0.5) }
                    }
                    Text("Use this when the highlighted lyric line is consistently early or late.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("About") {
                    Text("GlassMusic 0.1.0-beta.1 — Apple Music-style player. Spotify for metadata & recommendations, Piped / YouTube / NetEase for free audio, LRCLIB for synced lyrics. Not on the App Store: sideload only (AltStore / Sideloadly / TrollStore).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
        }
    }
}
