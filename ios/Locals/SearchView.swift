import SwiftUI

struct SearchView: View {
    @Environment(Player.self) private var player
    @State private var query = ""

    private var results: [Song] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return [] }
        return player.songs.filter {
            "\($0.artist) \($0.album) \($0.title)".localizedStandardContains(text)
        }
    }

    var body: some View {
        NavigationStack {
            List(results) { song in
                SongRow(song: song, list: results, showsCover: true)
            }
            .listStyle(.plain)
            .overlay {
                if query.isEmpty {
                    ContentUnavailableView("Find your music", systemImage: "magnifyingglass",
                                           description: Text("Artist, album or song"))
                } else if results.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .navigationTitle("Search")
            .searchable(text: $query, prompt: "Artist, album or song")
        }
    }
}
