import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @EnvironmentObject private var spotify: SpotifyService

    @State private var query = ""
    @State private var results: [Track] = []
    @State private var isSearching = false
    @State private var searched = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("搜索歌曲、艺人", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit { Task { await search() } }
                    if !query.isEmpty {
                        Button {
                            query = ""
                            results = []
                            searched = false
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(10)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                .padding()

                if isSearching {
                    ProgressView("正在搜索…")
                        .padding(.top, 32)
                } else if searched && results.isEmpty {
                    Text("没有找到结果，换个歌名或艺人试试")
                        .foregroundStyle(.secondary)
                        .padding(.top, 32)
                } else {
                    List(results) { track in
                        Button {
                            Task { await player.play(track: track, in: results) }
                        } label: {
                            TrackRow(track: track)
                        }
                    }
                    .listStyle(.plain)
                }
                Spacer()
            }
            .navigationTitle("搜索")
            .toolbar {
                ToolbarItem(placement: .bottomBar) {
                    Text(spotify.isLoggedIn
                         ? "使用 Spotify 搜索"
                         : "未登录——使用免费音源（Piped）搜索")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func search() async {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        isSearching = true
        defer { isSearching = false }
        if spotify.isLoggedIn {
            results = await spotify.searchTracks(trimmed)
        } else {
            results = await AudioService.searchTracks(trimmed)
        }
        searched = true
    }
}
