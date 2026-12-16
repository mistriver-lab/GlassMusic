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
                    TextField("Songs, artists", text: $query)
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
                    ProgressView("Searching…")
                        .padding(.top, 32)
                } else if searched && results.isEmpty {
                    Text("No results. Try a different song or artist.")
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
            .navigationTitle("Search")
            .toolbar {
                ToolbarItem(placement: .bottomBar) {
                    Text(spotify.isLoggedIn
                         ? "Searching Spotify"
                         : "Not signed in — searching free audio sources (Piped)")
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
